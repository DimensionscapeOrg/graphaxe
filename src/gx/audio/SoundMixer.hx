package gx.audio;

/**
 * Static convenience facade over {@link AudioEngine.shared}.
 */
class SoundMixer
{
	/** Shared-engine distance attenuation model. */
	public static var distanceModel(get, set):AudioDistanceModel;
	/** Shared-engine doppler factor. */
	public static var dopplerFactor(get, set):Float;
	/** Shared-engine listener. */
	public static var listener(get, never):AudioListener;
	/** Shared-engine master group. */
	public static var master(get, never):AudioGroup;
	/** Shared-engine music group. */
	public static var music(get, never):AudioGroup;
	/** Shared-engine muted flag. */
	public static var muted(get, set):Bool;
	/** Shared-engine sound effects group. */
	public static var soundEffects(get, never):AudioGroup;
	/** Shared-engine speed of sound. */
	public static var speedOfSound(get, set):Float;
	/** Shared-engine master volume. */
	public static var volume(get, set):Float;

	/** Pauses all shared-engine voices, optionally filtered to a mixer group subtree. */
	public static function pauseAll(?group:AudioGroup):Void
	{
		AudioEngine.shared.pauseAll(group);
	}

	/** Plays a sound through the shared engine. */
	public static function play(sound:Sound, ?options:PlaybackOptions):AudioVoice
	{
		return AudioEngine.shared.play(sound, options);
	}

	/** Plays a sound effect through the shared engine. */
	public static function playEffect(sound:Sound, ?options:PlaybackOptions):AudioVoice
	{
		return AudioEngine.shared.playEffect(sound, options);
	}

	/** Plays music through the shared engine. */
	public static function playMusic(sound:Sound, ?options:PlaybackOptions):AudioVoice
	{
		return AudioEngine.shared.playMusic(sound, options);
	}

	/** Resumes all shared-engine voices, optionally filtered to a mixer group subtree. */
	public static function resumeAll(?group:AudioGroup):Void
	{
		AudioEngine.shared.resumeAll(group);
	}

	/** Stops all shared-engine voices, optionally filtered to a mixer group subtree. */
	public static function stopAll(?group:AudioGroup):Void
	{
		AudioEngine.shared.stopAll(group);
	}

	private static function get_distanceModel():AudioDistanceModel
	{
		return AudioEngine.shared.distanceModel;
	}

	private static function set_distanceModel(value:AudioDistanceModel):AudioDistanceModel
	{
		AudioEngine.shared.distanceModel = value;
		return AudioEngine.shared.distanceModel;
	}

	private static function get_dopplerFactor():Float
	{
		return AudioEngine.shared.dopplerFactor;
	}

	private static function set_dopplerFactor(value:Float):Float
	{
		AudioEngine.shared.dopplerFactor = value;
		return AudioEngine.shared.dopplerFactor;
	}

	private static function get_listener():AudioListener
	{
		return AudioEngine.shared.listener;
	}

	private static function get_master():AudioGroup
	{
		return AudioEngine.shared.master;
	}

	private static function get_music():AudioGroup
	{
		return AudioEngine.shared.music;
	}

	private static function get_muted():Bool
	{
		return AudioEngine.shared.muted;
	}

	private static function set_muted(value:Bool):Bool
	{
		AudioEngine.shared.muted = value;
		return AudioEngine.shared.muted;
	}

	private static function get_soundEffects():AudioGroup
	{
		return AudioEngine.shared.soundEffects;
	}

	private static function get_speedOfSound():Float
	{
		return AudioEngine.shared.speedOfSound;
	}

	private static function set_speedOfSound(value:Float):Float
	{
		AudioEngine.shared.speedOfSound = value;
		return AudioEngine.shared.speedOfSound;
	}

	private static function get_volume():Float
	{
		return AudioEngine.shared.volume;
	}

	private static function set_volume(value:Float):Float
	{
		AudioEngine.shared.volume = value;
		return AudioEngine.shared.volume;
	}
}
