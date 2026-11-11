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
	/**
	 * Scale as `SHOW_ALL` does, so the design size fits, then grow the stage along the window's longer side instead of
	 * letterboxing: a wider window gets a wider stage, a taller one a taller stage, at the same scale.
	 */
	public static inline final EXPAND:ScaleMode = "expand";

	/** Returns `true` when the value is a known scale mode. */
	public static inline function isValid(value:ScaleMode):Bool
	{
		return value == SHOW_ALL || value == NO_BORDER || value == EXACT_FIT || value == NO_SCALE || value == EXPAND;
	}
}
