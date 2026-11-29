package gx._internal.lime.audio;

#if (lime_cffi && lime_openal && !(js && html5))
import gx.audio._internal.AudioStreamHandle;
import gx.errors.StateError;
import haxe.io.Bytes;
import lime.media.openal.AL;
import lime.media.openal.ALBuffer;
import lime.media.openal.ALSource;
import lime.utils.UInt8Array;

/**
 * An `AudioStream` on OpenAL: one source fed by a queue of buffers, one buffer per push, recycled once played.
 */
class LimeAudioStreamHandle implements AudioStreamHandle
{
	public var gain(get, set):Float;
	public var startThreshold(get, set):Int;

	private var capacity:Int;
	private var format:Int;
	private var frameBytes:Int;
	private var free:Array<ALBuffer> = [];
	private var gainValue:Float = 1.0;
	private var pending:Int = 0;
	private var playing:Bool = false;
	/** Frames in each queued buffer, oldest first. */
	private var queuedSizes:Array<Int> = [];
	private var sampleRate:Int;
	private var source:ALSource;
	private var started:Bool = false;
	private var startThresholdValue:Int = 0;
	private var underrunCount:Int = 0;

	public function new(sampleRate:Int, channels:Int, capacity:Int)
	{
		this.sampleRate = sampleRate;
		this.capacity = capacity;
		this.format = channels == 2 ? AL.FORMAT_STEREO16 : AL.FORMAT_MONO16;
		this.frameBytes = channels * 2;
		source = AL.createSource();
		if (source == null) throw new StateError("OpenAL gave no source for an AudioStream.");
		// Heard as is: relative to the listener, no distance attenuation; pan places it on the unit circle.
		AL.sourcei(source, AL.SOURCE_RELATIVE, AL.TRUE);
		AL.sourcef(source, AL.ROLLOFF_FACTOR, 0.0);
		AL.sourcei(source, AL.LOOPING, AL.FALSE);
		setPan(0.0);
	}

	public function push(samples:Bytes, frames:Int, byteOffset:Int):Int
	{
		if (source == null) return 0;
		recycle();
		var room = capacity - pending;
		if (room <= 0) return 0;
		var n = frames < room ? frames : room;
		var buffer = free.length > 0 ? free.pop() : AL.createBuffer();
		if (buffer == null) return 0;
		var size = n * frameBytes;
		AL.bufferData(buffer, format, UInt8Array.fromBytes(samples, byteOffset, size), size, sampleRate);
		AL.sourceQueueBuffer(source, buffer);
		queuedSizes.push(n);
		pending += n;
		if (playing) startIfReady();
		return n;
	}

	public function queuedFrames():Int
	{
		if (source == null) return 0;
		recycle();
		if (pending == 0) return 0;
		var state:Int = AL.getSourcei(source, AL.SOURCE_STATE);
		if (state != AL.PLAYING && state != AL.PAUSED) return pending;
		var offset:Int = AL.getSourcei(source, AL.SAMPLE_OFFSET);
		var left = pending - offset;
		return left > 0 ? left : 0;
	}

	public function underruns():Int
	{
		if (source != null && playing) startIfReady();
		return underrunCount;
	}

	public function play():Void
	{
		playing = true;
		startIfReady();
	}

	public function pause():Void
	{
		playing = false;
		if (source == null) return;
		var state:Int = AL.getSourcei(source, AL.SOURCE_STATE);
		if (state == AL.PLAYING) AL.sourcePause(source);
	}

	public function stop():Void
	{
		playing = false;
		started = false;
		if (source == null) return;
		AL.sourceStop(source);
		recycle();
	}

	public function setPan(value:Float):Void
	{
		if (source == null) return;
		var z = -Math.sqrt(Math.max(0.0, 1.0 - value * value));
		AL.source3f(source, AL.POSITION, value, 0.0, z);
	}

	public function dispose():Void
	{
		if (source == null) return;
		// Stopping marks every queued buffer played, so recycle unqueues them all before the source goes.
		AL.sourceStop(source);
		recycle();
		AL.deleteSource(source);
		source = null;
		for (buffer in free) AL.deleteBuffer(buffer);
		free = [];
		queuedSizes = [];
		pending = 0;
	}

	/** Starts (or restarts after running dry) once enough is queued. */
	private function startIfReady():Void
	{
		var state:Int = AL.getSourcei(source, AL.SOURCE_STATE);
		if (state == AL.PLAYING) return;
		if (state == AL.STOPPED && started)
		{
			// The source played everything it had: count it, and wait for the threshold again.
			underrunCount++;
			started = false;
			recycle();
		}
		if (state == AL.PAUSED || pending >= startThresholdValue || pending >= capacity)
		{
			if (pending == 0) return;
			AL.sourcePlay(source);
			started = true;
		}
	}

	/** Takes back the buffers OpenAL has finished with. */
	private function recycle():Void
	{
		var processed:Int = AL.getSourcei(source, AL.BUFFERS_PROCESSED);
		while (processed > 0)
		{
			var buffer = AL.sourceUnqueueBuffer(source);
			if (buffer == null) break;
			free.push(buffer);
			pending -= queuedSizes.shift();
			processed--;
		}
		if (pending < 0) pending = 0;
	}

	private function get_gain():Float
	{
		return gainValue;
	}

	private function set_gain(value:Float):Float
	{
		gainValue = value;
		if (source != null) AL.sourcef(source, AL.GAIN, value);
		return value;
	}

	private function get_startThreshold():Int
	{
		return startThresholdValue;
	}

	private function set_startThreshold(value:Int):Int
	{
		startThresholdValue = value;
		if (playing && source != null) startIfReady();
		return value;
	}
}
#end
