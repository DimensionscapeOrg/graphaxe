package gx.audio;

import gx.audio._internal.AudioStreamHandle;
import gx.errors.ArgumentError;
import gx.errors.StateError;
import haxe.io.Bytes;

/**
 * Plays PCM audio the application makes while it runs: a synthesizer, an emulator's sound chip, a decoder Graphaxe
 * does not have, voice chat. Frames passed to `push` play back to back in the order they came, without a gap as
 * long as more arrive before the queue runs dry.
 *
 * Samples are signed 16-bit little-endian, interleaved left then right for stereo. A stream belongs to an
 * `AudioGroup`, so the group's volume and mute and the engine's apply to it, as do the engine's `pauseAll`,
 * `resumeAll` and `stopAll`. After the engine recovers a lost audio device the stream plays on, but what was
 * queued is lost.
 *
 * Pace what you make by `queuedFrames`: push when it falls below the latency you want (two or three video frames'
 * worth is typical) and make less when it is above. Where there is no audio device, `hasOutput` is `false`, `push`
 * takes nothing and `queuedFrames` stays 0, so pace by the clock instead.
 *
 * ```haxe
 * var stream = new AudioStream(32000);
 * stream.play();
 * // each frame:
 * while (stream.hasOutput && stream.queuedFrames < 1600) stream.push(synth.render(512), 512);
 * ```
 */
class AudioStream
{
	/** 1 for mono, 2 for interleaved stereo. */
	public var channels(default, null):Int;
	/** The most frames that can wait to play; `push` takes no more than fits. */
	public var capacity(default, null):Int;
	/** Whether `dispose` has run. */
	public var disposed(default, null):Bool = false;
	/** The engine the stream plays through. */
	public var engine(default, null):AudioEngine;
	/** Mixer group whose volume and mute apply. Defaults to the engine's `soundEffects`. */
	public var group(get, set):AudioGroup;
	/** Whether there is an audio device to play to. Without one, pushed frames are dropped. */
	public var hasOutput(get, never):Bool;
	/** Whether `play` was called and neither `pause` nor `stop` since. A playing stream may be waiting for frames. */
	public var isPlaying(default, null):Bool = false;
	/** Stereo pan from `-1` (left) to `1` (right). */
	public var pan(get, set):Float;
	/** Frames pushed and not yet heard. */
	public var queuedFrames(get, never):Int;
	/** Seconds of audio pushed and not yet heard. */
	public var queuedTime(get, never):Float;
	/** Frames per second. */
	public var sampleRate(default, null):Int;
	/**
	 * Frames held back before playback starts, or starts again after the queue ran dry, so the first frames are not
	 * played the moment they arrive and run out at once. Defaults to 50 ms.
	 */
	public var startThreshold(get, set):Int;
	/** Times playback ran out of frames while playing, since the stream was made. */
	public var underruns(get, never):Int;
	/** Volume multiplier before group gain is applied. */
	public var volume(get, set):Float;

	private var frameBytes:Int;
	private var groupValue:AudioGroup;
	private var handle:AudioStreamHandle;
	private var panValue:Float = 0.0;
	private var pausedValue:Bool = false;
	private var startThresholdValue:Int;
	private var underrunsBeforeHandle:Int = 0;
	private var volumeValue:Float = 1.0;

	/**
	 * Makes a stopped, empty stream.
	 *
	 * @param sampleRate Frames per second, from 8000 to 192000.
	 * @param channels 1 (mono) or 2 (stereo).
	 * @param group Mixer group; also picks the engine. Defaults to the engine's `soundEffects`.
	 * @param engine Engine to play through when `group` is not given. Defaults to `AudioEngine.shared`.
	 * @param capacity The most frames that can wait to play, or 0 for half a second's worth.
	 * @throws ArgumentError If the rate, channel count or capacity is out of range.
	 * @throws StateError If the engine's backend cannot play streams.
	 */
	public function new(sampleRate:Int, channels:Int = 2, ?group:AudioGroup, ?engine:AudioEngine, capacity:Int = 0)
	{
		if (sampleRate < 8000 || sampleRate > 192000) throw new ArgumentError("AudioStream sample rate must be 8000-192000, not " + sampleRate + ".");
		if (channels != 1 && channels != 2) throw new ArgumentError("AudioStream channels must be 1 or 2, not " + channels + ".");
		if (capacity < 0) throw new ArgumentError("AudioStream capacity cannot be negative.");
		this.engine = group != null ? group.engine : (engine != null ? engine : AudioEngine.shared);
		if (this.engine.disposed) throw new StateError("AudioStream needs an engine that is not disposed.");
		this.sampleRate = sampleRate;
		this.channels = channels;
		this.capacity = capacity > 0 ? capacity : Std.int(sampleRate / 2);
		this.frameBytes = channels * 2;
		this.groupValue = group != null ? group : this.engine.soundEffects;
		this.startThresholdValue = clampThreshold(Std.int(sampleRate / 20));
		openHandle();
		this.engine.__addStream(this);
	}

	/**
	 * Queues frames to play after those already queued.
	 *
	 * @param samples Signed 16-bit little-endian samples, interleaved for stereo.
	 * @param frames Frames to queue (a frame is one sample per channel).
	 * @param byteOffset Where in `samples` the first frame starts.
	 * @return Frames queued: fewer than `frames` when the queue is near `capacity`, 0 when it is full or there is no
	 * output.
	 * @throws StateError If the stream is disposed.
	 * @throws ArgumentError If the range is outside `samples`.
	 */
	public function push(samples:Bytes, frames:Int, byteOffset:Int = 0):Int
	{
		if (disposed) throw new StateError("AudioStream is disposed.");
		if (samples == null || frames < 0 || byteOffset < 0 || byteOffset + frames * frameBytes > samples.length)
			throw new ArgumentError("AudioStream.push range is outside the samples.");
		if (frames == 0 || handle == null) return 0;
		try
		{
			return handle.push(samples, frames, byteOffset);
		}
		catch (_:Dynamic)
		{
			AudioEngine.requestAutoRecovery();
			return 0;
		}
	}

	/** Starts or resumes playback. With fewer than `startThreshold` frames queued it starts when they arrive. */
	public function play():Void
	{
		if (disposed) throw new StateError("AudioStream is disposed.");
		isPlaying = true;
		pausedValue = false;
		call(function(h) h.play());
	}

	/** Holds playback; what is queued waits for `play`. */
	public function pause():Void
	{
		if (disposed) return;
		if (isPlaying) pausedValue = true;
		isPlaying = false;
		call(function(h) h.pause());
	}

	/** Stops playback and drops everything queued. */
	public function stop():Void
	{
		if (disposed) return;
		isPlaying = false;
		pausedValue = false;
		call(function(h) h.stop());
	}

	/** Stops the stream and lets go of its output. */
	public function dispose():Void
	{
		if (disposed) return;
		isPlaying = false;
		pausedValue = false;
		closeHandle();
		disposed = true;
		engine.__removeStream(this);
	}

	@:allow(gx.audio.AudioEngine)
	private function __resumeIfPaused():Void
	{
		if (pausedValue) play();
	}

	@:allow(gx.audio.AudioEngine)
	private function __refreshHandle():Void
	{
		call(function(h)
		{
			h.gain = volumeValue * (groupValue != null ? groupValue.effectiveVolume : 1.0);
			h.setPan(panValue);
			h.startThreshold = startThresholdValue;
		});
	}

	@:allow(gx.audio.AudioEngine)
	private function __prepareForDeviceReset():Void
	{
		closeHandle();
	}

	@:allow(gx.audio.AudioEngine)
	private function __recoverAfterDeviceReset():Void
	{
		closeHandle();
		openHandle();
		if (isPlaying) call(function(h) h.play());
	}

	private function openHandle():Void
	{
		handle = engine.__createStreamHandle(sampleRate, channels, capacity);
		__refreshHandle();
	}

	private function closeHandle():Void
	{
		if (handle == null) return;
		try
		{
			underrunsBeforeHandle += handle.underruns();
		}
		catch (_:Dynamic) {}
		try
		{
			handle.dispose();
		}
		catch (_:Dynamic) {}
		handle = null;
	}

	private inline function call(action:AudioStreamHandle->Void):Void
	{
		if (handle != null)
		{
			try
			{
				action(handle);
			}
			catch (_:Dynamic)
			{
				AudioEngine.requestAutoRecovery();
			}
		}
	}

	private inline function clampThreshold(value:Int):Int
	{
		return value < 0 ? 0 : (value > capacity ? capacity : value);
	}

	function get_group():AudioGroup
	{
		return groupValue;
	}

	function set_group(value:AudioGroup):AudioGroup
	{
		if (value != null && value.engine != engine) throw new ArgumentError("AudioStream group must belong to the stream's engine.");
		groupValue = value != null ? value : engine.soundEffects;
		__refreshHandle();
		return groupValue;
	}

	function get_hasOutput():Bool
	{
		return handle != null;
	}

	function get_pan():Float
	{
		return panValue;
	}

	function set_pan(value:Float):Float
	{
		panValue = value < -1.0 ? -1.0 : (value > 1.0 ? 1.0 : value);
		__refreshHandle();
		return panValue;
	}

	function get_queuedFrames():Int
	{
		if (handle == null) return 0;
		try
		{
			return handle.queuedFrames();
		}
		catch (_:Dynamic)
		{
			AudioEngine.requestAutoRecovery();
			return 0;
		}
	}

	function get_queuedTime():Float
	{
		return get_queuedFrames() / sampleRate;
	}

	function get_startThreshold():Int
	{
		return startThresholdValue;
	}

	function set_startThreshold(value:Int):Int
	{
		startThresholdValue = clampThreshold(value);
		__refreshHandle();
		return startThresholdValue;
	}

	function get_underruns():Int
	{
		var current = 0;
		if (handle != null)
		{
			try
			{
				current = handle.underruns();
			}
			catch (_:Dynamic) {}
		}
		return underrunsBeforeHandle + current;
	}

	function get_volume():Float
	{
		return volumeValue;
	}

	function set_volume(value:Float):Float
	{
		volumeValue = value < 0.0 ? 0.0 : value;
		__refreshHandle();
		return volumeValue;
	}
}
