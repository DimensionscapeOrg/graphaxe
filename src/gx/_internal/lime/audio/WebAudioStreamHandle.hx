package gx._internal.lime.audio;

#if (js && html5)
import gx.audio._internal.AudioStreamHandle;
import gx.errors.StateError;
import haxe.io.Bytes;
import js.html.audio.AudioBuffer;
import js.html.audio.AudioBufferSourceNode;
import js.html.audio.AudioContext;
import js.html.audio.GainNode;
import js.html.audio.StereoPannerNode;
import lime.media.AudioManager;

private class Chunk
{
	public var buffer:AudioBuffer;
	public var frames:Int;
	/** Seconds into the buffer to start from (set when a pause cut it). */
	public var offset:Float = 0.0;
	public var node:AudioBufferSourceNode;
	public var start:Float = 0.0;
	public var end:Float = 0.0;

	public function new(buffer:AudioBuffer, frames:Int)
	{
		this.buffer = buffer;
		this.frames = frames;
	}
}

/**
 * An `AudioStream` on Web Audio: each push becomes a buffer scheduled to start where the previous one ends. Chunks
 * wait unscheduled while the stream is paused or still filling to its start threshold.
 */
class WebAudioStreamHandle implements AudioStreamHandle
{
	/** Scheduling lead: a chunk starts at least this far ahead, so it is not late before the browser runs it. */
	private static inline final LEAD:Float = 0.02;
	private static var sharedContext:AudioContext;

	public var gain(get, set):Float;
	public var startThreshold(get, set):Int;

	private var capacity:Int;
	private var channels:Int;
	private var context:AudioContext;
	private var gainNode:GainNode;
	private var gainValue:Float = 1.0;
	private var nextTime:Float = 0.0;
	private var panNode:StereoPannerNode;
	private var playing:Bool = false;
	private var sampleRate:Int;
	private var scheduled:Array<Chunk> = [];
	/** Chunks are being scheduled back to back (not paused, not waiting to refill). */
	private var started:Bool = false;
	private var startThresholdValue:Int = 0;
	private var underrunCount:Int = 0;
	private var waiting:Array<Chunk> = [];

	public function new(sampleRate:Int, channels:Int, capacity:Int)
	{
		this.sampleRate = sampleRate;
		this.channels = channels;
		this.capacity = capacity;
		context = resolveContext();
		gainNode = context.createGain();
		var output:js.html.audio.AudioNode = gainNode;
		if (js.Syntax.code("typeof {0}.createStereoPanner === 'function'", context))
		{
			panNode = context.createStereoPanner();
			gainNode.connect(panNode);
			output = panNode;
		}
		output.connect(context.destination);
	}

	public function push(samples:Bytes, frames:Int, byteOffset:Int):Int
	{
		if (context == null) return 0;
		var room = capacity - queuedFrames();
		if (room <= 0) return 0;
		var n = frames < room ? frames : room;
		var buffer = context.createBuffer(channels, n, sampleRate);
		var bytes:js.lib.Uint8Array = @:privateAccess samples.b;
		var view = new js.lib.DataView(bytes.buffer, bytes.byteOffset + byteOffset, n * channels * 2);
		for (ch in 0...channels)
		{
			var out = buffer.getChannelData(ch);
			var p = ch * 2;
			for (i in 0...n)
			{
				out[i] = view.getInt16(p, true) / 32768.0;
				p += channels * 2;
			}
		}
		var chunk = new Chunk(buffer, n);
		if (playing && started)
		{
			if (nextTime > context.currentTime)
			{
				schedule(chunk);
				return n;
			}
			noteRanDry();
		}
		waiting.push(chunk);
		startIfReady();
		return n;
	}

	public function queuedFrames():Int
	{
		if (context == null) return 0;
		prune();
		var now = context.currentTime;
		var frames = 0.0;
		for (chunk in scheduled) frames += (chunk.end - (chunk.start > now ? chunk.start : now)) * sampleRate;
		for (chunk in waiting) frames += chunk.frames - chunk.offset * sampleRate;
		return Std.int(frames + 0.5);
	}

	public function underruns():Int
	{
		if (playing && started && context != null && nextTime <= context.currentTime) noteRanDry();
		return underrunCount;
	}

	public function play():Void
	{
		playing = true;
		if (context != null && context.state == js.html.audio.AudioContextState.SUSPENDED) context.resume();
		startIfReady();
	}

	public function pause():Void
	{
		if (!playing) return;
		playing = false;
		started = false;
		if (context == null) return;
		// Cut what is scheduled and keep the unheard part waiting, in order, ahead of anything pushed since.
		var now = context.currentTime;
		var kept:Array<Chunk> = [];
		for (chunk in scheduled)
		{
			stopNode(chunk);
			if (chunk.end <= now) continue;
			if (chunk.start < now) chunk.offset += now - chunk.start;
			kept.push(chunk);
		}
		scheduled = [];
		waiting = kept.concat(waiting);
	}

	public function stop():Void
	{
		playing = false;
		started = false;
		for (chunk in scheduled) stopNode(chunk);
		scheduled = [];
		waiting = [];
	}

	public function setPan(value:Float):Void
	{
		if (panNode != null) panNode.pan.value = value;
	}

	public function dispose():Void
	{
		stop();
		if (gainNode != null) gainNode.disconnect();
		if (panNode != null) panNode.disconnect();
		gainNode = null;
		panNode = null;
		context = null;
	}

	private function startIfReady():Void
	{
		if (!playing || context == null || waiting.length == 0) return;
		var ready = 0.0;
		for (chunk in waiting) ready += chunk.frames - chunk.offset * sampleRate;
		if (ready < startThresholdValue && ready < capacity) return;
		nextTime = context.currentTime + LEAD;
		started = true;
		var list = waiting;
		waiting = [];
		for (chunk in list) schedule(chunk);
	}

	private function schedule(chunk:Chunk):Void
	{
		var node = context.createBufferSource();
		node.buffer = chunk.buffer;
		node.connect(gainNode);
		chunk.node = node;
		chunk.start = nextTime;
		chunk.end = nextTime + chunk.buffer.duration - chunk.offset;
		node.start(nextTime, chunk.offset);
		nextTime = chunk.end;
		scheduled.push(chunk);
	}

	/** Everything scheduled has played and nothing followed in time: count it and refill to the threshold. */
	private function noteRanDry():Void
	{
		prune();
		underrunCount++;
		started = false;
		nextTime = 0.0;
	}

	private function prune():Void
	{
		var now = context.currentTime;
		while (scheduled.length > 0 && scheduled[0].end <= now)
		{
			var chunk = scheduled.shift();
			chunk.node.disconnect();
			chunk.node = null;
		}
	}

	private static function stopNode(chunk:Chunk):Void
	{
		if (chunk.node == null) return;
		try
		{
			chunk.node.stop();
		}
		catch (_:Dynamic) {}
		chunk.node.disconnect();
		chunk.node = null;
	}

	private static function resolveContext():AudioContext
	{
		if (sharedContext != null) return sharedContext;
		var limeContext = AudioManager.context;
		if (limeContext != null && limeContext.web != null) return sharedContext = limeContext.web;
		var howler:Dynamic = js.Syntax.code("(typeof Howler !== 'undefined' && Howler.ctx) ? Howler.ctx : null");
		if (howler != null) return sharedContext = howler;
		var constructor:Dynamic = js.Syntax.code("(typeof window !== 'undefined') ? (window.AudioContext || window.webkitAudioContext) : null");
		if (constructor == null) throw new StateError("This browser has no Web Audio for an AudioStream.");
		return sharedContext = js.Syntax.construct(constructor);
	}

	private function get_gain():Float
	{
		return gainValue;
	}

	private function set_gain(value:Float):Float
	{
		gainValue = value;
		if (gainNode != null) gainNode.gain.value = value;
		return value;
	}

	private function get_startThreshold():Int
	{
		return startThresholdValue;
	}

	private function set_startThreshold(value:Int):Int
	{
		startThresholdValue = value;
		startIfReady();
		return value;
	}
}
#end
