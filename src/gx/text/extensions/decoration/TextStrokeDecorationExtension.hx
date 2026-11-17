package gx.text.extensions.decoration;

import gx.text.extensions.ITextDecorationExtension;
import gx.text.extensions.TextDecorationContext;
import gx.text.extensions.TextDecorationLayer;
import gx.text.extensions.builtin.TextStrokeFormatExtension;

/**
 * Decoration extension that outlines text: each glyph grown by the stroke's thickness, round at the corners, under the
 * fill. It costs one quad per glyph (`TextDecorationContext.drawGlyphOutline`): from the glyph's distance field when
 * the text renders through an MSDF atlas, otherwise from an outline tile cached beside the glyph's own.
 *
 * A field draws a format's stroke (`TextStrokeFormatExtension`) by itself, with this extension's defaults; attach an
 * instance to a field's extensions only to override the stroke's color, thickness, alpha or layer.
 */
class TextStrokeDecorationExtension implements ITextDecorationExtension {
	/** Stable extension id for bundle signatures and caches. */
	public static inline var EXTENSION_ID:String = "textStroke";
	/** The thickest stroke drawn, in pixels; thicker ones are drawn this thick. */
	public static inline var MAX_THICKNESS:Int = gx.text.TextGlyphRasterizer.MAX_STROKE_RADIUS;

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
		return EXTENSION_ID;
	}

	public function getVisualSignature():String {
		return (_colorOverride == null ? "" : Std.string(_colorOverride))
			+ "|" + (_thicknessOverride == null ? "" : Std.string(_thicknessOverride))
			+ "|" + Std.string(_alpha)
			+ "|" + Std.string(_layer).toLowerCase();
	}

	public function draw(context:TextDecorationContext):Void {
		appendCommands(context, _colorOverride, _thicknessOverride, _alpha, _layer);
	}

	/** Appends the stroke's outline commands for visible runs into an existing context. */
	public static function appendCommands(context:TextDecorationContext, ?colorOverride:Null<Int>, ?thicknessOverride:Null<Int>,
			alpha:Float = 1.0, layer:TextDecorationLayer = UNDER_TEXT):Void {
		context.forEachVisibleRun(function(line, run, runStartX, runEndX):Void {
			if (run == null || run.format == null || run.isNewline || run.hasAttachment) {
				return;
			}

			var thickness:Null<Int> = thicknessOverride != null ? thicknessOverride : TextStrokeFormatExtension.getStrokeThickness(run.format);
			if (thickness == null || thickness <= 0) {
				return;
			}

			var color:Int = colorOverride != null ? colorOverride : _resolveStrokeColor(run.format);
			context.drawGlyphOutline(line, run, runStartX, color, thickness > MAX_THICKNESS ? MAX_THICKNESS : thickness, alpha, layer);
		});
	}

	private static inline function _resolveStrokeColor(format:Dynamic):Int {
		var color:Null<Int> = TextStrokeFormatExtension.getStrokeColor(format);
		return color == null ? 0x000000 : color;
	}
}
