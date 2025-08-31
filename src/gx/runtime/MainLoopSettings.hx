package gx.runtime;

/**
 * Graphaxe-owned main-loop and frame-pacing settings.
 */
class MainLoopSettings
{
	/** Inherit the frame rate from the active host loop or window. */
	public static inline final INHERIT_TARGET_FRAME_RATE:Float = 0.0;

	/** Selects how Graphaxe advances time relative to host callbacks. */
	public var mode:MainLoopMode;

	/** High-level pacing policy used when Graphaxe configures the host loop. */
	public var profile:MainLoopProfile;

	/** Preferred target frame rate, or `INHERIT_TARGET_FRAME_RATE` to use the host default. */
	public var targetFrameRate:Float;

	/** Requested vertical-sync behavior. */
	public var vsyncMode:VSyncMode;

	/** Controls how much frame metrics work Graphaxe performs at runtime. */
	public var frameMetricsMode:FrameMetricsMode;

	/**
	 * Creates a main-loop settings object.
	 *
	 * @param mode Loop advancement mode.
	 * @param profile High-level pacing profile.
	 * @param targetFrameRate Preferred frame rate, or `INHERIT_TARGET_FRAME_RATE` to inherit the host default.
	 * @param vsyncMode Requested vertical-sync policy.
	 * @param frameMetricsMode Runtime profiling depth.
	 */
	public function new(mode:MainLoopMode = MainLoopMode.HOST_DRIVEN, profile:MainLoopProfile = MainLoopProfile.BALANCED, targetFrameRate:Float = INHERIT_TARGET_FRAME_RATE,
			vsyncMode:VSyncMode = VSyncMode.OFF, frameMetricsMode:FrameMetricsMode = FrameMetricsMode.RENDER)
	{
		this.mode = MainLoopMode.normalize(mode);
		this.profile = MainLoopProfile.isValid(profile) ? profile : MainLoopProfile.BALANCED;
		this.targetFrameRate = normalizeFrameRate(targetFrameRate);
		this.vsyncMode = VSyncMode.isValid(vsyncMode) ? vsyncMode : VSyncMode.OFF;
		this.frameMetricsMode = FrameMetricsMode.isValid(frameMetricsMode) ? frameMetricsMode : FrameMetricsMode.RENDER;
	}

	/**
	 * Copies settings from another instance.
	 *
	 * @param other The source settings. `null` leaves the current values unchanged.
	 */
	public function copyFrom(other:MainLoopSettings):Void
	{
		if (other == null) return;
		mode = MainLoopMode.normalize(other.mode);
		profile = MainLoopProfile.isValid(other.profile) ? other.profile : MainLoopProfile.BALANCED;
		targetFrameRate = normalizeFrameRate(other.targetFrameRate);
		vsyncMode = VSyncMode.isValid(other.vsyncMode) ? other.vsyncMode : VSyncMode.OFF;
		frameMetricsMode = FrameMetricsMode.isValid(other.frameMetricsMode) ? other.frameMetricsMode : FrameMetricsMode.RENDER;
	}

	/**
	 * Creates a copy of these settings.
	 *
	 * @return A new settings instance with the same normalized values.
	 */
	public function clone():MainLoopSettings
	{
		return new MainLoopSettings(mode, profile, targetFrameRate, vsyncMode, frameMetricsMode);
	}

	/**
	 * Formats the settings as a short human-readable label.
	 *
	 * @return A label suitable for diagnostics or UI.
	 */
	public function describe():String
	{
		return mode.getLabel() + " - " + profile.getLabel() + " - " + formatFrameRate(targetFrameRate) + " - VSync " + vsyncMode.getLabel() + " - "
			+ frameMetricsMode.getLabel() + " Metrics";
	}

	/**
	 * Creates the default Graphaxe main-loop settings.
	 *
	 * @return A new settings instance using the standard defaults.
	 */
	public static inline function defaults():MainLoopSettings
	{
		return new MainLoopSettings();
	}

	private static inline function normalizeFrameRate(value:Float):Float
	{
		return value > 0.0 ? value : INHERIT_TARGET_FRAME_RATE;
	}

	private static function formatFrameRate(value:Float):String
	{
		if (!(value > 0.0)) return "host fps";
		var rounded = Math.round(value);
		return Math.abs(value - rounded) < 0.0001 ? Std.string(rounded) + " fps" : Std.string(value) + " fps";
	}
}
