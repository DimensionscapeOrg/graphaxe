package gx.text.extensions;

import gx.text.RichTextField;
import gx.text.layout.LineBox;
import gx.text.layout.LayoutRun;
import gx.text.layout.TextLayout;
import gx.text._internal.renderer.TilemapTextRenderer;

@:access(gx.text.RichTextField)
/**
 * Draw-time context passed to decoration extensions.
 *
 * Extensions use this object to inspect visible runs and emit rectangle or glyph-copy commands
 * without touching renderer internals directly.
 */
class TextDecorationContext {
	private static inline var VERTICAL_GUTTER:Float = 2.0;

	/** Field currently being decorated. */
	public var field(default, null):Null<RichTextField>;
	/** Layout currently being drawn. */
	public var layout(default, null):Null<TextLayout>;
	/** Active renderer for the current draw pass. */
	public var renderer(default, null):Null<TilemapTextRenderer>;
	/** First visible line index for the current draw pass. */
	public var startLineIndex(default, null):Int;
	/** Rectangle commands emitted during the current draw pass. */
	public var commands(default, null):Array<TextDecorationRect>;
	/** Glyph-copy commands emitted during the current draw pass. */
	public var glyphCommands(default, null):Array<TextDecorationGlyphCommand>;
	/** Outline commands emitted during the current draw pass. */
	public var outlineCommands(default, null):Array<TextDecorationOutlineCommand>;

	/** Creates an empty decoration context. */
	public function new() {
		field = null;
		layout = null;
		renderer = null;
		startLineIndex = 0;
		commands = [];
		glyphCommands = [];
		outlineCommands = [];
	}

	/** Prepares the context for a new draw pass. */
	public inline function begin(field:RichTextField, layout:TextLayout, renderer:TilemapTextRenderer, startLineIndex:Int):Void {
		this.field = field;
		this.layout = layout;
		this.renderer = renderer;
		this.startLineIndex = startLineIndex < 0 ? 0 : startLineIndex;
		commands.resize(0);
		glyphCommands.resize(0);
		outlineCommands.resize(0);
	}

	/** Whether the current draw pass emitted anything to draw. */
	public inline function hasCommands():Bool {
		return commands.length > 0 || glyphCommands.length > 0 || outlineCommands.length > 0;
	}

	/** Clears the commands without starting a draw pass. */
	public inline function clearCommands():Void {
		commands.resize(0);
		glyphCommands.resize(0);
		outlineCommands.resize(0);
	}

	/** Emits a solid rectangle decoration command. */
	public inline function drawSolidRect(x:Float, y:Float, width:Float, height:Float, color:Int, alpha:Float = 1.0,
		layer:TextDecorationLayer = OVER_TEXT):Void {
		if (width <= 0.0 || height <= 0.0 || alpha <= 0.0) {
			return;
		}

		commands.push(new TextDecorationRect(x, y, width, height, color, alpha, layer));
	}

	/** Emits a horizontal line decoration command. */
	public inline function drawHorizontalLine(x:Float, y:Float, width:Float, thickness:Float, color:Int, alpha:Float = 1.0,
		layer:TextDecorationLayer = OVER_TEXT):Void {
		if (thickness <= 0.0) {
			return;
		}

		drawSolidRect(x, y - (thickness * 0.5), width, thickness, color, alpha, layer);
	}

	/** Emits glyph-copy commands for effects such as a shadow: the run's glyphs drawn again at each offset. */
	public inline function drawGlyphCopies(line:LineBox, run:LayoutRun, runStartX:Float, color:Int, offsets:Array<TextDecorationGlyphOffset>, alpha:Float = 1.0,
		layer:TextDecorationLayer = UNDER_TEXT):Void {
		if (line == null || run == null || offsets == null || offsets.length == 0 || alpha <= 0.0 || run.isNewline || run.hasAttachment || run.glyphLength <= 0) {
			return;
		}

		glyphCommands.push(new TextDecorationGlyphCommand(run, line.baselineY, runStartX, color, alpha, offsets, layer));
	}

	/**
	 * Emits an outline of a run's glyphs, grown by `thickness` pixels with round corners: one quad per glyph, drawn from
	 * the glyph's distance field on an MSDF atlas, otherwise from an outline tile cached beside the glyph's own. Prefer
	 * it to glyph copies for strokes: a ring of copies costs a quad per direction and can't round its corners.
	 */
	public inline function drawGlyphOutline(line:LineBox, run:LayoutRun, runStartX:Float, color:Int, thickness:Int, alpha:Float = 1.0,
		layer:TextDecorationLayer = UNDER_TEXT):Void {
		if (line == null || run == null || thickness <= 0 || alpha <= 0.0 || run.isNewline || run.hasAttachment || run.glyphLength <= 0) {
			return;
		}

		outlineCommands.push(new TextDecorationOutlineCommand(run, line.baselineY, runStartX, color, alpha, thickness, layer));
	}

	/** Visits each currently visible layout run with its local horizontal bounds. */
	public function forEachVisibleRun(visitor:LineBox->LayoutRun->Float->Float->Void):Void {
		if (layout == null || renderer == null || visitor == null) {
			return;
		}

		var lines:Array<LineBox> = layout.lineBoxes;
		var lineStart:Int = startLineIndex;
		if (lineStart < 0) {
			lineStart = 0;
		}

		for (i in lineStart...lines.length) {
			var line:LineBox = lines[i];
			if (!_isLineVisible(line) || line.visibleLength <= 0) {
				continue;
			}

			var runStartX:Float = line.x + renderer.contentOffsetX;
			for (run in line.runs) {
				var runEndX:Float = runStartX + run.width;
				visitor(line, run, runStartX, runEndX);
				runStartX = runEndX;
			}
		}
	}

	private inline function _isLineVisible(line:LineBox):Bool {
		if (renderer == null || line == null || line.y < VERTICAL_GUTTER - 0.001) {
			return false;
		}

		if (line.y <= VERTICAL_GUTTER + 0.001) {
			return true;
		}

		return line.y + line.height <= renderer.height + 0.001;
	}
}
