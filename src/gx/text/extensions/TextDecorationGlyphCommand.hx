package gx.text.extensions;

import gx.text.layout.LayoutRun;

/**
 * A glyph-copy decoration command emitted by a `TextDecorationContext`.
 *
 * These commands are used for effects that need additional glyph draws, such as text stroke.
 */
class TextDecorationGlyphCommand {
	/** The layout run whose glyphs should be copied. */
	public var run:LayoutRun;
	/** Baseline Y position for the source run. */
	public var baselineY:Float;
	/** Run start X position in field-local coordinates. */
	public var runStartX:Float;
	/** Color applied to the copied glyphs. */
	public var color:Int;
	/** Alpha applied to the copied glyphs. */
	public var alpha:Float;
	/** Offsets for each glyph-copy pass. */
	public var offsets:Array<TextDecorationGlyphOffset>;
	/** Draw layer for the copied glyphs. */
	public var layer:TextDecorationLayer;

	/** Creates a new glyph-copy decoration command. */
	public function new(run:LayoutRun, baselineY:Float, runStartX:Float, color:Int, alpha:Float, offsets:Array<TextDecorationGlyphOffset>,
			layer:TextDecorationLayer) {
		this.run = run;
		this.baselineY = baselineY;
		this.runStartX = runStartX;
		this.color = color;
		this.alpha = alpha;
		this.offsets = offsets;
		this.layer = layer;
	}
}
