package gx.runtime;

/**
 * Controls how much frame metrics work Graphaxe performs at runtime.
 */
enum abstract FrameMetricsMode(String) from String to String
{
	/** Disable render and update profiling. */
	var OFF = "off";

	/** Keep render metrics enabled but skip update-phase timings. */
	var RENDER = "render";

	/** Enable both render metrics and update-phase timings. */
	var FULL = "full";

	/** @return A short human-readable label for the mode. */
	public inline function getLabel():String
	{
		return switch (this)
		{
			case OFF: "Off";
			case FULL: "Full";
			default: "Render";
		};
	}

	/** @return A longer description of the mode's profiling behavior. */
	public inline function getDescription():String
	{
		return switch (this)
		{
			case OFF: "Disable Graphaxe frame profiling and update timing work.";
			case FULL: "Collect both render metrics and update-phase timings for deeper diagnostics.";
			default: "Keep render metrics available while skipping the extra update-phase timing overhead.";
		};
	}

	/** @return All supported frame metrics modes. */
	public static inline function values():Array<FrameMetricsMode>
	{
		return [OFF, RENDER, FULL];
	}

	/**
	 * @param value Candidate frame metrics mode.
	 * @return `true` when the mode is valid.
	 */
	public static inline function isValid(value:FrameMetricsMode):Bool
	{
		return value == OFF || value == RENDER || value == FULL;
	}
}
