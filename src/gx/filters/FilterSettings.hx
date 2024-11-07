package gx.filters;

/**
 * Global runtime switches affecting filter behavior.
 */
class FilterSettings
{
	// Default to the higher-quality path; the demo can still toggle this at runtime with 'M'.
	/** Whether filters that support it should use their multi-pass implementation. */
	public static var useMultiPass:Bool = true;

	/** Toggles the global multi-pass filter setting. */
	public static function toggleMultiPass():Bool
	{
		useMultiPass = !useMultiPass;
		return useMultiPass;
	}

	/** Returns a human-readable label for the current multi-pass mode. */
	public static function modeLabel():String
	{
		return useMultiPass ? "Multi-pass" : "Single-pass";
	}
}
