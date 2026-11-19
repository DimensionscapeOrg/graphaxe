package gx.audio;

import gx.audio._internal.AudioVoiceHandle;

/**
 * Spatially aware playback instance returned by {@link AudioEngine}.
 */
class AudioVoice extends SoundChannel implements gx.motion.tween.Tweenable
{
	/** Mixer group controlling this voice. */
	public var group(get, set):AudioGroup;
	/** Alias for `volume`. */
	public var gain(get, set):Float;
	/** Number of extra plays after the first one. Use `-1` for infinite looping. */
	public var loops(get, set):Int;
	/** Maximum audible distance for spatial playback. */
	public var maxDistance(get, set):Float;
	/** Stereo pan from `-1` (left) to `1` (right). */
	public var pan(get, set):Float;
	/** Playback pitch multiplier. */
	public var pitch(get, set):Float;
	/** Reference distance used for attenuation. */
	public var referenceDistance(get, set):Float;
	/** Rolloff multiplier used by attenuation. */
	public var rolloffFactor(get, set):Float;
	/** Sound asset being played. */
	public var sound(default, null):Sound;
	/** Whether the voice uses spatial positioning. */
	public var spatial(get, set):Bool;
	/** Volume multiplier before group gain is applied. */
	public var volume(get, set):Float;
	/** Spatial X coordinate. */
	public var x(get, set):Float;
	/** Spatial Y coordinate. */
	public var y(get, set):Float;
	/** Spatial Z coordinate. */
	public var z(get, set):Float;

	private var groupValue:AudioGroup;
	private var handle:AudioVoiceHandle;
	private var lastPosition:Float;
	private var loopsValue:Int;
	private var maxDistanceValue:Float;
	private var panValue:Float;
	private var pitchValue:Float;
	private var rangeEnd:Float;
	private var rangeStart:Float;
	private var recoveryPrepared:Bool = false;
	private var recoveryResumePlaying:Bool = false;
	private var recoveryResumePosition:Float = 0.0;
	private var referenceDistanceValue:Float;
	private var rolloffFactorValue:Float;
	private var spatialValue:Bool;
	private var engine:AudioEngine;
	private var engineIndex:Int = -1;
	private var volumeValue:Float;
	private var xValue:Float;
	private var yValue:Float;
	private var zValue:Float;

	@:allow(gx.audio.AudioEngine)
	private function new(engine:AudioEngine, sound:Sound, handle:AudioVoiceHandle, options:PlaybackOptions)
	{
		super(new SoundTransform(options.volume, options.pan));
		this.engine = engine;
		this.sound = sound;
		this.handle = handle;
		this.groupValue = options.group != null ? options.group : this.engine.soundEffects;
		this.volumeValue = options.volume;
		this.loopsValue = normalizeLoops(options.loops);
		this.maxDistanceValue = options.maxDistance;
		this.panValue = clampPan(options.pan);
		this.pitchValue = options.pitch;
		this.referenceDistanceValue = options.referenceDistance;
		// Mirror the setter invariant: the LINEAR distance model divides by
		// (maxDistance - referenceDistance), so the constructor path (which bypasses
		// the setters) must also keep maxDistance >= referenceDistance.
		if (this.maxDistanceValue < this.referenceDistanceValue) this.maxDistanceValue = this.referenceDistanceValue;
		this.rolloffFactorValue = options.rolloffFactor;
		this.spatialValue = options.spatial;
		this.xValue = options.x;
		this.yValue = options.y;
		this.zValue = options.z;
		this.soundTransformValue.volume = volumeValue;
		this.soundTransformValue.pan = panValue;
		this.lastPosition = options.startTime;
		this.rangeStart = options.rangeStart;
		this.rangeEnd = options.rangeEnd;
	}

	override function __applySoundTransform(value:SoundTransform):Void
	{
		if (value == null) value = new SoundTransform();
		volumeValue = value.volume;
		panValue = clampPan(value.pan);
		this.soundTransformValue.volume = volumeValue;
		this.soundTransformValue.pan = panValue;
		__refreshHandle();
	}

	override function __getPosition():Float
	{
		if (handle == null) return lastPosition;
		try
		{
			lastPosition = handle.position;
		}
		catch (_:Dynamic)
		{
			AudioEngine.requestAutoRecovery(engine);
		}
		return lastPosition;
	}

	override function __pausePlayback():Void
	{
		if (handle != null)
		{
			try
			{
				lastPosition = handle.position;
				handle.pause();
			}
			catch (_:Dynamic)
			{
				AudioEngine.requestAutoRecovery(engine);
			}
		}
	}

	override function __resumePlayback():Void
	{
		if (handle != null)
		{
			try
			{
				handle.resume();
				__refreshHandle();
			}
			catch (_:Dynamic)
			{
				AudioEngine.requestAutoRecovery(engine);
			}
		}
	}

	override function __setPosition(value:Float):Float
	{
		if (value < 0.0) value = 0.0;
		lastPosition = value;
		if (handle != null)
		{
			try
			{
				handle.position = value;
			}
			catch (_:Dynamic)
			{
				AudioEngine.requestAutoRecovery(engine);
			}
		}
		return value;
	}

	override function __stopPlayback():Void
	{
		if (handle != null)
		{
			try
			{
				lastPosition = handle.position;
			}
			catch (_:Dynamic) {}

			try
			{
				handle.stop();
			}
			catch (_:Dynamic) {}

			try
			{
				handle.dispose();
			}
			catch (_:Dynamic) {}
			handle = null;
		}
		recoveryPrepared = false;
		recoveryResumePlaying = false;
		recoveryResumePosition = lastPosition;
		engine.__removeVoice(this);
	}

	function get_gain():Float
	{
		return get_volume();
	}

	function set_gain(value:Float):Float
	{
		return set_volume(value);
	}

	function get_group():AudioGroup
	{
		return groupValue;
	}

	function set_group(value:AudioGroup):AudioGroup
	{
		groupValue = value != null ? value : engine.soundEffects;
		__refreshHandle();
		return groupValue;
	}

	function get_loops():Int
	{
		return loopsValue;
	}

	function set_loops(value:Int):Int
	{
		loopsValue = normalizeLoops(value);
		__refreshHandle();
		return loopsValue;
	}

	function get_maxDistance():Float
	{
		return maxDistanceValue;
	}

	function set_maxDistance(value:Float):Float
	{
		if (value < 0.0) value = 0.0;
		if (value < referenceDistanceValue) value = referenceDistanceValue;
		maxDistanceValue = value;
		__refreshHandle();
		return maxDistanceValue;
	}

	function get_pan():Float
	{
		return panValue;
	}

	function set_pan(value:Float):Float
	{
		panValue = clampPan(value);
		soundTransformValue.pan = panValue;
		__refreshHandle();
		return panValue;
	}

	function get_pitch():Float
	{
		return pitchValue;
	}

	function set_pitch(value:Float):Float
	{
		if (value <= 0.0) value = 1.0;
		pitchValue = value;
		__refreshHandle();
		return pitchValue;
	}

	function get_referenceDistance():Float
	{
		return referenceDistanceValue;
	}

	function set_referenceDistance(value:Float):Float
	{
		if (value <= 0.0) value = 1.0;
		referenceDistanceValue = value;
		if (maxDistanceValue < referenceDistanceValue) maxDistanceValue = referenceDistanceValue;
		__refreshHandle();
		return referenceDistanceValue;
	}

	function get_rolloffFactor():Float
	{
		return rolloffFactorValue;
	}

	function set_rolloffFactor(value:Float):Float
	{
		if (value < 0.0) value = 0.0;
		rolloffFactorValue = value;
		__refreshHandle();
		return rolloffFactorValue;
	}

	function get_spatial():Bool
	{
		return spatialValue;
	}

	function set_spatial(value:Bool):Bool
	{
		spatialValue = value;
		__refreshHandle();
		return spatialValue;
	}

	function get_volume():Float
	{
		return volumeValue;
	}

	function set_volume(value:Float):Float
	{
		if (value < 0.0) value = 0.0;
		volumeValue = value;
		soundTransformValue.volume = volumeValue;
		__refreshHandle();
		return volumeValue;
	}

	function get_x():Float
	{
		return xValue;
	}

	function set_x(value:Float):Float
	{
		xValue = value;
		__refreshHandle();
		return xValue;
	}

	function get_y():Float
	{
		return yValue;
	}

	function set_y(value:Float):Float
	{
		yValue = value;
		__refreshHandle();
		return yValue;
	}

	function get_z():Float
	{
		return zValue;
	}

	function set_z(value:Float):Float
	{
		zValue = value;
		__refreshHandle();
		return zValue;
	}

	@:allow(gx.audio.AudioEngine)
	private function __complete():Void
	{
		if (handle == null) return;
		try
		{
			lastPosition = handle.position;
		}
		catch (_:Dynamic) {}

		try
		{
			handle.dispose();
		}
		catch (_:Dynamic) {}
		handle = null;
		recoveryPrepared = false;
		recoveryResumePlaying = false;
		recoveryResumePosition = lastPosition;
		engine.__removeVoice(this);
		__notifyComplete();
	}

	@:allow(gx.audio.AudioEngine)
	private function __refreshHandle():Void
	{
		if (handle == null) return;
		try
		{
			handle.gain = volumeValue * (groupValue != null ? groupValue.effectiveVolume : 1.0);
			handle.loops = loopsValue;
			handle.pitch = pitchValue;
			handle.setPan(panValue);
			handle.setSpatial(spatialValue, xValue, yValue, zValue, referenceDistanceValue, rolloffFactorValue, maxDistanceValue);
		}
		catch (_:Dynamic)
		{
			AudioEngine.requestAutoRecovery(engine);
		}
	}

	@:allow(gx.audio.AudioEngine)
	private function __prepareForDeviceReset():Void
	{
		recoveryPrepared = true;
		recoveryResumePlaying = isPlaying;
		recoveryResumePosition = lastPosition;

		if (handle != null)
		{
			try
			{
				recoveryResumePosition = handle.position;
			}
			catch (_:Dynamic) {}

			try
			{
				handle.stop();
			}
			catch (_:Dynamic) {}

			try
			{
				handle.dispose();
			}
			catch (_:Dynamic) {}

			handle = null;
		}

		lastPosition = recoveryResumePosition;
		isPlaying = false;
	}

	@:allow(gx.audio.AudioEngine)
	private function __recoverAfterDeviceReset():Void
	{
		var resumePlaying = recoveryPrepared ? recoveryResumePlaying : isPlaying;
		var resumePosition = recoveryPrepared ? recoveryResumePosition : lastPosition;
		recoveryPrepared = false;
		recoveryResumePlaying = false;
		recoveryResumePosition = resumePosition;

		if (handle != null)
		{
			try
			{
				resumePosition = handle.position;
			}
			catch (_:Dynamic) {}

			try
			{
				handle.dispose();
			}
			catch (_:Dynamic) {}
			handle = null;
		}

		lastPosition = resumePosition;

		if (sound == null || sound.__data == null || sound.__playbackBackend == null)
		{
			isPlaying = false;
			return;
		}

		var options = PlaybackOptions.__acquire();
		options.group = groupValue;
		options.loops = loopsValue;
		options.maxDistance = maxDistanceValue;
		options.pan = panValue;
		options.pitch = pitchValue;
		options.referenceDistance = referenceDistanceValue;
		options.rolloffFactor = rolloffFactorValue;
		options.spatial = spatialValue;
		options.startTime = resumePosition;
		options.rangeStart = rangeStart;
		options.rangeEnd = rangeEnd;
		options.volume = volumeValue;
		options.x = xValue;
		options.y = yValue;
		options.z = zValue;

		try
		{
			handle = sound.__playbackBackend.createVoice(sound.__data, options, function():Void
			{
				__complete();
			});
			__refreshHandle();
			if (!resumePlaying && handle != null) handle.pause();
			isPlaying = resumePlaying;
			isComplete = false;
		}
		catch (_:Dynamic)
		{
			handle = null;
			isPlaying = false;
		}

		options.__recycle();
	}

	private static inline function clampPan(value:Float):Float
	{
		if (value < -1.0) return -1.0;
		if (value > 1.0) return 1.0;
		return value;
	}

	private static inline function normalizeLoops(value:Int):Int
	{
		if (value < -1) return -1;
		return value;
	}

	@:allow(gx.audio.AudioEngine)
	private inline function __setEngineIndex(value:Int):Void
	{
		engineIndex = value;
	}

	@:allow(gx.audio.AudioEngine)
	private inline function __getEngineIndex():Int
	{
		return engineIndex;
	}

	/** `VOLUME`, `PITCH` or `PAN`; see {@link gx.motion.tween.Tweenable}. */
	public function getTweenValue(property:gx.motion.tween.TweenProperty):Float
	{
		return switch (property)
		{
			case VOLUME: volume;
			case PITCH: pitch;
			case PAN: pan;
			default: 0.0;
		}
	}

	/** Sets `VOLUME`, `PITCH` or `PAN`; see {@link gx.motion.tween.Tweenable}. */
	public function setTweenValue(property:gx.motion.tween.TweenProperty, value:Float):Void
	{
		switch (property)
		{
			case VOLUME: volume = value;
			case PITCH: pitch = value;
			case PAN: pan = value;
			default:
		}
	}
}
