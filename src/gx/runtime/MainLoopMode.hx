package gx.runtime;

/**
 * Selects how Graphaxe advances time relative to host callbacks.
 */
enum abstract MainLoopMode(String) from String to String
{
	/** Advance during the host update callback and render during the host render callback. */
	var HOST_DRIVEN = "hostDriven";

	/** Accumulate host update time and advance in fixed-size simulation steps. */
	var FIXED_STEP = "fixedStep";

	/** Advance from presentation timing just before rendering. */
	var PRESENTATION_DRIVEN = "renderDriven";

	/** @deprecated Use PRESENTATION_DRIVEN. */
	@:deprecated("Use PRESENTATION_DRIVEN instead.")
	var RENDER_DRIVEN = "renderDriven";

	/** @return A short human-readable label for the mode. */
	public inline function getLabel():String
	{
		if (MainLoopMode.isPresentationDriven(this)) return "Presentation Driven";
		return this == FIXED_STEP ? "Fixed Step" : "Host Driven";
	}

	/** @return A longer description of the mode's runtime behavior. */
	public inline function getDescription():String
	{
		if (MainLoopMode.isPresentationDriven(this))
		{
			return "Advances from presentation timing just before rendering so simulation and draws stay tightly paired.";
		}
		return this == FIXED_STEP
			? "Accumulates host time and advances in deterministic fixed-size simulation steps."
			: "Uses the host update callback for time advancement and the host render callback for drawing.";
	}

	/** @return All supported public loop modes. */
	public static inline function values():Array<MainLoopMode>
	{
		return [HOST_DRIVEN, FIXED_STEP, PRESENTATION_DRIVEN];
	}

	/**
	 * @param value Candidate loop mode.
	 * @return `true` when the mode is valid.
	 */
	public static inline function isValid(value:MainLoopMode):Bool
	{
		return value == HOST_DRIVEN || value == FIXED_STEP || isPresentationDriven(value);
	}

	/**
	 * @param value Candidate loop mode.
	 * @return `true` when the value resolves to the presentation-driven mode.
	 */
	public static inline function isPresentationDriven(value:MainLoopMode):Bool
	{
		return value == PRESENTATION_DRIVEN;
	}

	/**
	 * Normalizes aliases and invalid values to a supported mode.
	 *
	 * @param value Candidate loop mode.
	 * @return A supported loop mode.
	 */
	public static inline function normalize(value:MainLoopMode):MainLoopMode
	{
		if (value == FIXED_STEP) return FIXED_STEP;
		return isPresentationDriven(value) ? PRESENTATION_DRIVEN : HOST_DRIVEN;
	}
}
