package gx._internal.lime.audio;

import lime.math.Vector4;
import lime.media.AudioBuffer;
import lime.media.AudioSource;
import gx.audio._internal.AudioVoiceHandle;
#if (lime_cffi && lime_openal)
import lime.media.openal.AL;
@:access(lime.media.AudioSource)
@:access(lime._internal.backend.native.NativeAudioSource)
#end

class LimeAudioVoiceHandle implements AudioVoiceHandle
{
	private static inline final MILLISECONDS_PER_SECOND:Float = 1000.0;

	public var gain(get, set):Float;
	public var loops(get, set):Int;
	public var pitch(get, set):Float;
	public var position(get, set):Float;

	private var backend:LimeAudioBackend;
	private var completedCallback:Void->Void;
	private var disposed:Bool = false;
	private var gainValue:Float = 1.0;
	private var fallbackPosition:Vector4 = new Vector4();
	private var loopsValue:Int = 0;
	private var loopStartPositionValue:Float = 0.0;
	private var maxDistanceValue:Float = 10000.0;
	private var panValue:Float = 0.0;
	private var pitchValue:Float = 1.0;
	// The part of the sound played, as the source's offset and length (seconds); a zero length is the whole sound
	private var rangeLength:Float = 0.0;
	private var rangeStart:Float = 0.0;
	private var referenceDistanceValue:Float = 1.0;
	private var rolloffFactorValue:Float = 1.0;
	private var sourceBuffer:AudioBuffer;
	private var source:AudioSource;
	private var spatialEnabled:Bool = false;
	private var xValue:Float = 0.0;
	private var yValue:Float = 0.0;
	private var zValue:Float = 0.0;

	public function new(backend:LimeAudioBackend, source:AudioSource, completedCallback:Void->Void, startPosition:Float = 0.0, rangeStart:Float = 0.0,
			rangeLength:Float = 0.0)
	{
		this.backend = backend;
		this.rangeStart = rangeStart;
		this.rangeLength = rangeLength;
		this.source = source;
		this.sourceBuffer = source != null ? source.buffer : null;
		this.loopStartPositionValue = startPosition > 0.0 ? startPosition : 0.0;
		this.completedCallback = completedCallback;
		if (source != null) source.onComplete.add(source_onComplete);
	}

	public function dispose():Void
	{
		if (disposed) return;
		disposed = true;
		if (source != null)
		{
			source.onComplete.remove(source_onComplete);
			backend.cancelTogether(source);
			source.dispose();
			source = null;
		}
	}

	public function pause():Void
	{
		if (source == null) return;
		backend.cancelTogether(source);
		source.pause();
	}

	public function resume():Void
	{
		if (source != null) backend.playSource(source);
		applySpatialState();
	}

	public function setPan(value:Float):Void
	{
		if (value < -1.0) value = -1.0;
		if (value > 1.0) value = 1.0;
		panValue = value;
		applySpatialState();
	}

	public function setSpatial(enabled:Bool, x:Float, y:Float, z:Float, referenceDistance:Float, rolloffFactor:Float, maxDistance:Float):Void
	{
		spatialEnabled = enabled;
		xValue = x;
		yValue = y;
		zValue = z;
		referenceDistanceValue = referenceDistance;
		rolloffFactorValue = rolloffFactor;
		maxDistanceValue = maxDistance;
		applySpatialState();
	}

	public function stop():Void
	{
		if (source != null) backend.cancelTogether(source);
		if (source != null) source.stop();
	}

	function get_gain():Float
	{
		return gainValue;
	}

	function set_gain(value:Float):Float
	{
		gainValue = value;
		if (source != null) source.gain = gainValue;
		return gainValue;
	}

	function get_loops():Int
	{
		// Lime counts them down
		return loopsValue == -1 || source == null ? loopsValue : source.loops;
	}

	function set_loops(value:Int):Int
	{
		if (value < -1) value = -1;
		loopsValue = value;
		if (source != null) source.loops = value >= 0 ? value : 0;
		return loopsValue;
	}

	function get_pitch():Float
	{
		return pitchValue;
	}

	function set_pitch(value:Float):Float
	{
		// Set along with everything else whenever any of it changes, as when a sound fades. On the web each time puts off
		// the timer a sound ends by, which for a streamed one, faded to its end, then never ran out
		if (value == pitchValue) return value;
		pitchValue = value;
		if (source != null) source.pitch = value;
		return pitchValue;
	}

	function get_position():Float
	{
		if (source == null) return 0.0;
		// lime counts from the range's start; positions are in the whole sound's time
		return rangeStart + source.currentTime / MILLISECONDS_PER_SECOND;
	}

	function set_position(value:Float):Float
	{
		if (value < rangeStart) value = rangeStart;
		if (source != null) source.currentTime = Std.int((value - rangeStart) * MILLISECONDS_PER_SECOND);
		return value;
	}

	private function applySpatialState():Void
	{
		if (source == null) return;

		#if (lime_cffi && lime_openal)
		var nativeBackend = source.__backend;
		var nativeHandle = nativeBackend != null ? nativeBackend.handle : null;
		if (nativeHandle != null)
		{
			AL.sourcei(nativeHandle, AL.SOURCE_RELATIVE, spatialEnabled ? AL.FALSE : AL.TRUE);
			AL.sourcef(nativeHandle, AL.REFERENCE_DISTANCE, referenceDistanceValue);
			AL.sourcef(nativeHandle, AL.ROLLOFF_FACTOR, rolloffFactorValue);
			AL.sourcef(nativeHandle, AL.MAX_DISTANCE, maxDistanceValue);

			if (spatialEnabled)
			{
				AL.source3f(nativeHandle, AL.POSITION, xValue, yValue, zValue);
			}
			else
			{
				var z = -1.0 * Math.sqrt(Math.max(0.0, 1.0 - panValue * panValue));
				AL.source3f(nativeHandle, AL.POSITION, panValue, 0.0, z);
			}

			backend.__restoreDistanceModel();
			return;
		}
		#end

		var position = source.position;
		if (position == null) position = fallbackPosition;

		if (spatialEnabled)
		{
			position.x = xValue;
			position.y = yValue;
			position.z = zValue;
		}
		else
		{
			position.x = backend.listenerX + panValue;
			position.y = backend.listenerY;
			position.z = backend.listenerZ - Math.sqrt(Math.max(0.0, 1.0 - panValue * panValue));
		}

		source.position = position;
		backend.__restoreDistanceModel();
	}

	private function source_onComplete():Void
	{
		if (disposed) return;
		if (loopsValue == -1 && restartInfiniteLoop()) return;
		if (completedCallback != null) completedCallback();
	}

	private function restartInfiniteLoop():Bool
	{
		if (sourceBuffer == null) return false;

		if (source != null)
		{
			source.onComplete.remove(source_onComplete);
			source.dispose();
		}

		source = rangeLength > 0.0 ? new AudioSource(sourceBuffer, Std.int(rangeStart * MILLISECONDS_PER_SECOND), Std.int(rangeLength * MILLISECONDS_PER_SECOND))
			: new AudioSource(sourceBuffer);
		source.loops = 0;
		source.onComplete.add(source_onComplete);
		source.gain = gainValue;
		source.pitch = pitchValue;
		// a range loops from its start; otherwise loops restart where playback started
		if (rangeLength <= 0.0 && loopStartPositionValue > 0.0) source.currentTime = Std.int(loopStartPositionValue * MILLISECONDS_PER_SECOND);
		source.play();
		applySpatialState();
		return true;
	}
}
