package gx.text;

/**
 * Glyph anti-alias policy used by rich text rendering.
 */
abstract AntiAliasType(String) from String to String
{
	/** Normal anti-aliasing. */
	public static inline final NORMAL:AntiAliasType = "normal";
	/** Subpixel-position-aware rasterization when supported. */
	public static inline final SUBPIXEL:AntiAliasType = "subpixel";

	/** @return `true` when the value is one of the supported constants. */
	public static inline function isValid(value:AntiAliasType):Bool
	{
		return value == NORMAL || value == SUBPIXEL;
	}
}
