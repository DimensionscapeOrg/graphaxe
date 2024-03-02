package gx.utils;

/**
 * Stage scaling modes used by Graphaxe windows and views.
 */
abstract ScaleMode(String) from String to String
{
	/** Preserve aspect ratio and fit within the viewport. */
	public static inline final SHOW_ALL:ScaleMode = "showAll";
	/** Preserve aspect ratio and fill the viewport, cropping if necessary. */
	public static inline final NO_BORDER:ScaleMode = "noBorder";
	/** Stretch independently in each axis to fill the viewport. */
	public static inline final EXACT_FIT:ScaleMode = "exactFit";
	/** Disable automatic scaling and resize the stage directly. */
	public static inline final NO_SCALE:ScaleMode = "noScale";

	/** Returns `true` when the value is a known scale mode. */
	public static inline function isValid(value:ScaleMode):Bool
	{
		return value == SHOW_ALL || value == NO_BORDER || value == EXACT_FIT || value == NO_SCALE;
	}
}
