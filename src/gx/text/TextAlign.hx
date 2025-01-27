package gx.text;

/**
 * Horizontal alignment options for `gx.text.RichTextField` paragraph layout.
 */
enum TextAlign {
	/** Align text to the left edge of the available line box. */
    LEFT;
	/** Center text inside the available line box. */
    CENTER;
	/** Align text to the right edge of the available line box. */
    RIGHT;
	/** Stretch eligible whitespace so the line spans the full available width. */
    JUSTIFY;
}
