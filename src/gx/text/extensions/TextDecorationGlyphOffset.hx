package gx.text.extensions;

/**
 * A relative offset used when re-drawing glyph copies for effects such as strokes or shadows.
 */
class TextDecorationGlyphOffset {
	/** Horizontal offset in pixels. */
	public var x:Float;
	/** Vertical offset in pixels. */
	public var y:Float;

	/** Creates a new glyph-copy offset. */
	public function new(x:Float, y:Float) {
		this.x = x;
		this.y = y;
	}
}
