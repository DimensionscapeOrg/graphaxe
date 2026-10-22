package gx.text;

/**
 * How glyphs are fitted to the pixel grid, as in Flash's `flash.text.GridFitType`. It applies while a
 * field maps to the device by translation alone (not scaled, rotated or projected); otherwise glyphs
 * are sampled smoothly at their laid-out positions. Native targets; in the browser glyph placement
 * follows the browser's own text path.
 */
abstract GridFitType(String) from String to String
{
	/** Glyphs keep their laid-out positions and are sampled smoothly. */
	public static inline final NONE:GridFitType = "none";
	/** Each glyph starts on a whole device pixel: the crispest stems, spacing within half a pixel. The default. */
	public static inline final PIXEL:GridFitType = "pixel";
	/** Glyphs are placed to a quarter pixel from rasters shifted by their phase: exact spacing, for centred or moving text. */
	public static inline final SUBPIXEL:GridFitType = "subpixel";

	/** @return `true` when the value is one of the supported constants. */
	public static inline function isValid(value:GridFitType):Bool
	{
		return value == NONE || value == PIXEL || value == SUBPIXEL;
	}
}
