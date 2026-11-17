package gx.text.extensions;

import gx.text.layout.LayoutRun;

/**
 * An outline decoration command emitted by a `TextDecorationContext`: a run's glyphs grown by `thickness` pixels.
 *
 * The renderer draws it as one quad per glyph: from the glyph's distance field when the run renders through an MSDF
 * atlas, otherwise from an outline tile cached beside the glyph's own (its coverage grown by the thickness).
 */
class TextDecorationOutlineCommand {
	/** The layout run whose glyphs are outlined. */
	public var run:LayoutRun;
	/** Baseline Y position for the source run. */
	public var baselineY:Float;
	/** Run start X position in field-local coordinates. */
	public var runStartX:Float;
	/** The outline's color. */
	public var color:Int;
	/** The outline's alpha. */
	public var alpha:Float;
	/** How far the outline reaches past the glyphs' edges, in pixels. */
	public var thickness:Int;
	/** Draw layer for the outline. */
	public var layer:TextDecorationLayer;

	/** Creates an outline decoration command. */
	public function new(run:LayoutRun, baselineY:Float, runStartX:Float, color:Int, alpha:Float, thickness:Int, layer:TextDecorationLayer) {
		this.run = run;
		this.baselineY = baselineY;
		this.runStartX = runStartX;
		this.color = color;
		this.alpha = alpha;
		this.thickness = thickness;
		this.layer = layer;
	}
}
