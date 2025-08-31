package gx.runtime;

/**
 * High-level frame pacing profiles for Graphaxe's host loop integration.
 */
enum abstract MainLoopProfile(String) from String to String
{
	var BALANCED = "balanced";
	var PRECISION = "precision";
	var LOW_ENERGY = "lowEnergy";
	var UNCAPPED = "uncapped";

	/** @return A short human-readable label for the profile. */
	public inline function getLabel():String
	{
		return switch (this)
		{
			case PRECISION: "Precision";
			case LOW_ENERGY: "Low Energy";
			case UNCAPPED: "Uncapped";
			default: "Balanced";
		};
	}

	/** @return A longer description of the profile's intent. */
	public inline function getDescription():String
	{
		return switch (this)
		{
			case PRECISION: "Biases frame pacing toward tighter timing and responsiveness when the host supports it.";
			case LOW_ENERGY: "Prefers lower CPU work and gentler pacing over the tightest possible frame cadence.";
			case UNCAPPED: "Signals benchmark-style or intentionally uncapped rendering when the host can honor it.";
			default: "Keeps a practical default balance between responsiveness, pacing stability, and energy use.";
		};
	}

	/** @return All supported public loop profiles. */
	public static inline function values():Array<MainLoopProfile>
	{
		return [BALANCED, PRECISION, LOW_ENERGY, UNCAPPED];
	}

	/**
	 * @param value Candidate profile.
	 * @return `true` when the profile is valid.
	 */
	public static inline function isValid(value:MainLoopProfile):Bool
	{
		return value == BALANCED || value == PRECISION || value == LOW_ENERGY || value == UNCAPPED;
	}
}
