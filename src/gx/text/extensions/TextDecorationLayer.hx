package gx.text.extensions;

/**
 * Controls whether decoration visuals are drawn below or above the fill glyphs.
 */
enum abstract TextDecorationLayer(Int) from Int to Int {
	/** Draw decoration visuals before the main text glyphs. */
	var UNDER_TEXT = 0;
	/** Draw decoration visuals after the main text glyphs. */
	var OVER_TEXT = 1;
}
