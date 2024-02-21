package gx.utils;

/**
 * Common alignment keywords used across layout and positioning helpers.
 */
abstract Align(String) from String to String
{
	/** Left horizontal alignment. */
	public static inline final LEFT:Align = "left";
	/** Right horizontal alignment. */
	public static inline final RIGHT:Align = "right";
	/** Top vertical alignment. */
	public static inline final TOP:Align = "top";
	/** Bottom vertical alignment. */
	public static inline final BOTTOM:Align = "bottom";
	/** Center alignment. */
	public static inline final CENTER:Align = "center";

	/** Returns `true` when the value is a known alignment keyword. */
	public static inline function isValid(value:Align):Bool
	{
		return value == LEFT || value == RIGHT || value == TOP || value == BOTTOM || value == CENTER;
	}

	/** Returns `true` when the value is valid for horizontal alignment. */
	public static inline function isValidHorizontal(value:Align):Bool
	{
		return value == LEFT || value == CENTER || value == RIGHT;
	}

	/** Returns `true` when the value is valid for vertical alignment. */
	public static inline function isValidVertical(value:Align):Bool
	{
		return value == TOP || value == CENTER || value == BOTTOM;
	}
}
