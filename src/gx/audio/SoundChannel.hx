package gx.audio;

import gx.events.EventDispatcher;

/**
 * Handle for a single sound playback instance.
 *
 * @event Event.SOUND_COMPLETE Dispatched when playback reaches its natural end.
 */
class SoundChannel extends EventDispatcher
{
	/**
	 * Placeholder left-channel peak level. Real-time metering is not
	 * implemented; this always reports `1.0` and must not be treated as a
	 * live signal measurement.
	 */
	public var leftPeak(default, null):Float = 1.0;
	/**
	 * Placeholder right-channel peak level. Real-time metering is not
	 * implemented; this always reports `1.0` and must not be treated as a
	 * live signal measurement.
	 */
	public var rightPeak(default, null):Float = 1.0;
	/** Current playback position in seconds. */
	public var position(get, set):Float;
	/** Current playback transform. */
	public var soundTransform(get, set):SoundTransform;
	/** Whether playback reached completion naturally. */
	public var isComplete(default, null):Bool = false;
	/** Whether playback is currently active. */
	public var isPlaying(default, null):Bool = false;

	@:allow(gx.audio.AudioVoice)
	@:allow(gx.audio)
	private var soundTransformValue:SoundTransform;

	private var disposed:Bool = false;

	/**
	 * Creates a new playback channel wrapper.
	 *
	 * @param soundTransform Optional initial transform.
	 */
	public function new(?soundTransform:SoundTransform)
	{
		super();
		soundTransformValue = soundTransform != null ? soundTransform.clone() : new SoundTransform();
	}

	/** Stops playback immediately and resets the active state. */
	public function stop():Void
	{
		__stopPlayback();
		isPlaying = false;
		isComplete = false;
	}

	/**
	 * Releases the underlying playback handle and resources. Safe to call
	 * multiple times; subsequent calls have no effect.
	 */
	public function dispose():Void
	{
		if (disposed) return;
		disposed = true;
		stop();
	}

	/** Pauses playback if the channel is currently active. */
	public function pause():Void
	{
		if (!isPlaying || isComplete) return;
		__pausePlayback();
		isPlaying = false;
	}

	/** Resumes playback if the channel is paused and not complete. */
	public function resume():Void
	{
		if (isPlaying || isComplete) return;
		__resumePlayback();
		isPlaying = true;
	}

	@:noCompletion @:dox(hide) @:allow(gx.audio)
	private function __notifyStarted():Void
	{
		isPlaying = true;
		isComplete = false;
	}

	@:noCompletion @:dox(hide) @:allow(gx.audio)
	private function __notifyComplete():Void
	{
		isPlaying = false;
		isComplete = true;
		dispatchEventWith(gx.events.Event.SOUND_COMPLETE);
	}

	function get_position():Float
	{
		return __getPosition();
	}

	function set_position(value:Float):Float
	{
		return __setPosition(value);
	}

	function get_soundTransform():SoundTransform
	{
		return soundTransformValue.clone();
	}

	function set_soundTransform(value:SoundTransform):SoundTransform
	{
		soundTransformValue = value != null ? value.clone() : new SoundTransform();
		__applySoundTransform(soundTransformValue);
		return soundTransformValue;
	}

	@:noCompletion @:dox(hide) function __getPosition():Float
	{
		return 0.0;
	}

	@:noCompletion @:dox(hide) function __setPosition(value:Float):Float
	{
		return value;
	}

	@:noCompletion @:dox(hide) function __applySoundTransform(value:SoundTransform):Void {}
	@:noCompletion @:dox(hide) function __stopPlayback():Void {}
	@:noCompletion @:dox(hide) function __pausePlayback():Void {}
	@:noCompletion @:dox(hide) function __resumePlayback():Void {}
}
