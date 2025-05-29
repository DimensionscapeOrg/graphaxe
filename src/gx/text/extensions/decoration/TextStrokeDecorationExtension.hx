package gx.text.extensions.decoration;

import haxe.ds.IntMap;
import gx.text.extensions.ITextDecorationExtension;
import gx.text.extensions.TextDecorationContext;
import gx.text.extensions.TextDecorationGlyphOffset;
import gx.text.extensions.TextDecorationLayer;
import gx.text.extensions.builtin.TextStrokeFormatExtension;

/**
 * Decoration extension that draws a simple outline by re-rendering glyph copies around the fill.
 */
class TextStrokeDecorationExtension implements ITextDecorationExtension {
	private static var _offsetsByThickness:IntMap<Array<TextDecorationGlyphOffset>>;
	private var _colorOverride:Null<Int>;
	private var _thicknessOverride:Null<Int>;
	private var _alpha:Float;
	private var _layer:TextDecorationLayer;

	/** Creates a text-stroke renderer with optional overrides. */
	public function new(?colorOverride:Null<Int>, ?thicknessOverride:Null<Int>, alpha:Float = 1.0, layer:TextDecorationLayer = UNDER_TEXT) {
		_colorOverride = colorOverride;
		_thicknessOverride = thicknessOverride;
		_alpha = alpha;
		_layer = layer;
	}

	public function getId():String {
		return "textStroke";
	}

	public function getVisualSignature():String {
		return (_colorOverride == null ? "" : Std.string(_colorOverride))
			+ "|" + (_thicknessOverride == null ? "" : Std.string(_thicknessOverride))
			+ "|" + Std.string(_alpha)
			+ "|" + Std.string(_layer).toLowerCase();
	}

	public function draw(context:TextDecorationContext):Void {
		context.forEachVisibleRun(function(line, run, runStartX, runEndX):Void {
			if (run == null || run.format == null || run.isNewline || run.hasAttachment) {
				return;
			}

			var thickness:Null<Int> = _thicknessOverride != null ? _thicknessOverride : TextStrokeFormatExtension.getStrokeThickness(run.format);
			if (thickness == null || thickness <= 0) {
				return;
			}

			var color:Int = _colorOverride != null ? _colorOverride : _resolveStrokeColor(run.format);
			context.drawGlyphCopies(line, run, runStartX, color, _getStrokeOffsets(thickness), _alpha, _layer);
		});
	}

	private static function _getStrokeOffsets(thickness:Int):Array<TextDecorationGlyphOffset> {
		if (_offsetsByThickness == null) {
			_offsetsByThickness = new IntMap();
		}

		var resolvedThickness:Int = thickness;
		if (resolvedThickness < 1) {
			resolvedThickness = 1;
		} else if (resolvedThickness > 3) {
			resolvedThickness = 3;
		}

		var cached:Array<TextDecorationGlyphOffset> = _offsetsByThickness.get(resolvedThickness);
		if (cached != null) {
			return cached;
		}

		cached = [];
		for (radius in 1...resolvedThickness + 1) {
			cached.push(new TextDecorationGlyphOffset(-radius, 0));
			cached.push(new TextDecorationGlyphOffset(radius, 0));
			cached.push(new TextDecorationGlyphOffset(0, -radius));
			cached.push(new TextDecorationGlyphOffset(0, radius));
			cached.push(new TextDecorationGlyphOffset(-radius, -radius));
			cached.push(new TextDecorationGlyphOffset(radius, -radius));
			cached.push(new TextDecorationGlyphOffset(-radius, radius));
			cached.push(new TextDecorationGlyphOffset(radius, radius));
		}

		_offsetsByThickness.set(resolvedThickness, cached);
		return cached;
	}

	private static inline function _resolveStrokeColor(format:Dynamic):Int {
		var color:Null<Int> = TextStrokeFormatExtension.getStrokeColor(format);
		return color == null ? 0x000000 : color;
	}
}
