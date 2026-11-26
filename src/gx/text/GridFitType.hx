package gx.text;

/**
 * How glyphs are fitted to the pixel grid, as in Flash's `flash.text.GridFitType`. It applies while a field is upright
 * on the screen, at any scale: glyphs are rasterized at the size they come out. In a field that's turned or projected,
 * and in one that's growing or shrinking until it stops, they're sampled smoothly at their laid-out positions.
 */
abstract GridFitType(String) from String to String
{
	/** Glyphs keep their laid-out positions and are sampled smoothly. */
	public static inline final NONE:GridFitType = "none";
	/** Each glyph starts on a whole pixel of the screen: every letter the same, spacing within half a pixel. The default. */
	public static inline final PIXEL:GridFitType = "pixel";
	/** Glyphs are placed to a quarter pixel from rasters shifted by their phase: even spacing, for small, scaled or centred text. */
	public static inline final SUBPIXEL:GridFitType = "subpixel";
	/** What new fields are given. */
	public static var defaultGridFitType(default, set):GridFitType = PIXEL;

	/** @return `true` when the value is one of the supported constants. */
	public static inline function isValid(value:GridFitType):Bool
	{
		return value == NONE || value == PIXEL || value == SUBPIXEL;
	}

	private static function set_defaultGridFitType(value:GridFitType):GridFitType
	{
		return defaultGridFitType = isValid(value) ? value : PIXEL;
	}
}
