package gx.runtime;

/**
 * Selects the requested vertical-sync behavior for Graphaxe windows.
 */
enum abstract VSyncMode(String) from String to String
{
	var OFF = "off";
	var ON = "on";
	var ADAPTIVE = "adaptive";
	var AUTO = "auto";

	/** @return A short human-readable label for the mode. */
	public inline function getLabel():String
	{
		return switch (this)
		{
			case ON: "On";
			case ADAPTIVE: "Adaptive";
			case AUTO: "Auto";
			default: "Off";
		};
	}

	/** @return A longer description of the mode's runtime behavior. */
	public inline function getDescription():String
	{
		return switch (this)
		{
			case ON: "Request standard vertical sync and accept the added present latency that usually comes with it.";
			case ADAPTIVE: "Prefer synced presentation when possible while allowing fallback behavior on missed frames.";
			case AUTO: "Let the host pick the most appropriate sync policy for the current platform and backend.";
			default: "Avoid requesting vertical sync so the host can present as soon as it is ready.";
		};
	}

	/** @return All supported public vertical-sync modes. */
	public static inline function values():Array<VSyncMode>
	{
		return [OFF, ON, ADAPTIVE, AUTO];
	}

	/**
	 * @param value Candidate vertical-sync mode.
	 * @return `true` when the mode is valid.
	 */
	public static inline function isValid(value:VSyncMode):Bool
	{
		return value == OFF || value == ON || value == ADAPTIVE || value == AUTO;
	}
}
