package gx.ui;

/**
 * Orientation options for scroll bars and other directional controls.
 */
abstract Orientation(String) from String to String
{
	/** Horizontal orientation. */
	public static inline final HORIZONTAL:Orientation = "horizontal";
	/** Vertical orientation. */
	public static inline final VERTICAL:Orientation = "vertical";

	/** @return `true` when the value is one of the supported constants. */
	public static inline function isValid(value:Orientation):Bool
	{
		return value == HORIZONTAL || value == VERTICAL;
	}
}
