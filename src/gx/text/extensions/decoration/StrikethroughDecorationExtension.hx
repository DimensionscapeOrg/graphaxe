package gx.text.extensions.decoration;

import gx.text.extensions.ITextDecorationExtension;
import gx.text.extensions.TextDecorationContext;
import gx.text.extensions.TextDecorationLayer;
import gx.text.extensions.builtin.StrikethroughFormatExtension;

/**
 * Decoration extension that draws strikethrough lines for runs marked with the
 * `StrikethroughFormatExtension` value.
 */
@:access(gx.text.RichTextFormat)
class StrikethroughDecorationExtension implements ITextDecorationExtension {
	/** Stable extension id for bundle signatures and caches. */
	public static inline var EXTENSION_ID:String = "strikethrough";

	private var _colorOverride:Null<Int>;
	private var _alpha:Float;

	/** Creates a strikethrough renderer with optional color override and alpha. */
	public function new(?colorOverride:Null<Int>, alpha:Float = 1.0) {
		_colorOverride = colorOverride;
		_alpha = alpha;
	}

	public function getId():String {
		return EXTENSION_ID;
	}

	public function getVisualSignature():String {
		return (_colorOverride == null ? "" : Std.string(_colorOverride)) + "|" + Std.string(_alpha);
	}

	public function draw(context:TextDecorationContext):Void {
		appendCommands(context, _colorOverride, _alpha);
	}

	/** Appends strikethrough commands for visible runs into an existing context. */
	public static function appendCommands(context:TextDecorationContext, ?colorOverride:Null<Int>, alpha:Float = 1.0):Void {
		context.forEachVisibleRun(function(line, run, runStartX, runEndX):Void {
			if (run == null || run.format == null || StrikethroughFormatExtension.getStrikethrough(run.format) != true) {
				return;
			}

			var lineWidth:Float = runEndX - runStartX;
			if (lineWidth <= 0.0) {
				return;
			}

			var thickness:Float = Math.max(1.0, Math.ceil(run.format.__resolvedSize / 12));
			var runAscent:Float = run.format.__lineAscent > 0.0 ? run.format.__lineAscent : line.ascent;
			var strikeY:Float = line.baselineY - (runAscent * 0.28);
			var color:Int = colorOverride != null ? colorOverride : run.format.__resolvedColor;
			context.drawHorizontalLine(runStartX, strikeY, lineWidth, thickness, color, alpha, TextDecorationLayer.OVER_TEXT);
		});
	}
}
