package gx.text;

/**
 * Horizontal auto-size modes for {@link TextField} and {@link RichTextField}.
 */
abstract TextFieldAutoSize(String) from String to String
{
	/** Disable auto-size. */
	public static inline final NONE:TextFieldAutoSize = "none";
	/** Grow or shrink from the left edge. */
	public static inline final LEFT:TextFieldAutoSize = "left";
	/** Grow or shrink symmetrically around the center. */
	public static inline final CENTER:TextFieldAutoSize = "center";
	/** Grow or shrink from the right edge. */
	public static inline final RIGHT:TextFieldAutoSize = "right";

	/** @return `true` when the value is one of the supported constants. */
	public static inline function isValid(value:TextFieldAutoSize):Bool
	{
		return value == NONE || value == LEFT || value == CENTER || value == RIGHT;
	}
}
