package gx.text._internal.html5;

import lime.graphics.Image;
import lime.graphics.ImageBuffer;
import lime.graphics.ImageType;
import lime.text.Glyph;
import lime.utils.UInt8Array;
import gx.display.BitmapData;
import gx.text.Font;
import gx.text.TextGlyphRasterizer.RasterizedGlyph;
import gx.text.engine.GlyphMaskAdjuster;
import gx.text.engine.TextShapingSettings;

#if (js && html5)
import js.Browser;
import js.html.CanvasElement;
import js.html.CanvasRenderingContext2D;
#end

@:access(gx.text.Font)
final class Html5GlyphRasterizer {
	#if (js && html5)
	private static inline var GLYPH_PADDING:Int = 2;
	private static var _canvas:CanvasElement;
	private static var _context:CanvasRenderingContext2D;
	#end

	/** A glyph `pixelRatio` times its size, which may be any number of times. */
	public static function rasterize(font:Font, glyph:Glyph, size:Int, pixelRatio:Float = 1.0, xPhaseBucket:Int = 0, xPhaseBucketCount:Int = 1,
			?shapingSettings:TextShapingSettings):RasterizedGlyph {
		#if !(js && html5)
		return null;
		#else
		var codepoint:Int = cast glyph;
		if (font == null || codepoint <= 32) {
			return _createEmptyGlyph();
		}

		var scale:Float = pixelRatio > 0.0 ? pixelRatio : 1.0;
		var pixels:Float = size * scale;
		var phaseCount:Int = xPhaseBucketCount <= 1 ? 1 : xPhaseBucketCount;
		var phase:Float = ((xPhaseBucket % phaseCount + phaseCount) % phaseCount) / phaseCount;
		var padding:Int = GLYPH_PADDING + TextGlyphRasterizer.getAdditionalSceneAntialiasPadding();
		var cssFont:String = Html5TextTools.getCssFontForResolvedFont(font.fontName, pixels, font.fontStyle);
		var context:CanvasRenderingContext2D = _getContext();
		context.font = cssFont;
		context.textAlign = "left";
		context.textBaseline = "alphabetic";

		var glyphText:String = String.fromCharCode(codepoint);
		var metrics:Dynamic = context.measureText(glyphText);
		var advanceWidth:Float = _readMetric(metrics, "width", 0.0);
		var left:Float = _readMetric(metrics, "actualBoundingBoxLeft", 0.0);
		var right:Float = _readMetric(metrics, "actualBoundingBoxRight", advanceWidth > 0.0 ? advanceWidth : 0.0);
		var ascent:Float = _readMetric(metrics, "actualBoundingBoxAscent", pixels * 0.8);
		var descent:Float = _readMetric(metrics, "actualBoundingBoxDescent", pixels * 0.2);
		if (left + right <= 0.01 || ascent + descent <= 0.01) {
			return _createEmptyGlyph();
		}

		// The glyph's origin is on a whole pixel of the tile, as it's drawn at one of the screen's, or past it by its phase.
		var originX:Int = padding + Math.ceil(left);
		var baselineY:Int = padding + Math.ceil(ascent);
		var canvasWidth:Int = originX + Math.ceil(right + phase) + padding;
		var canvasHeight:Int = baselineY + Math.ceil(descent) + padding;
		_canvas.width = canvasWidth;
		_canvas.height = canvasHeight;
		context.fillStyle = "#ffffff";
		context.fillRect(0, 0, canvasWidth, canvasHeight);
		context.font = cssFont;
		context.textAlign = "left";
		context.textBaseline = "alphabetic";
		context.fillStyle = "#000000";
		context.fillText(glyphText, originX + phase, baselineY);

		return new RasterizedGlyph(_createBitmapDataFromCanvas(canvasWidth, canvasHeight, TextShapingSettings.resolve(shapingSettings)), -originX / scale,
			baselineY / scale, 1.0 / scale, originX - left + phase, baselineY - ascent, left + right, ascent + descent);
		#end
	}

	#if (js && html5)
	private static function _getContext():CanvasRenderingContext2D {
		if (_context == null) {
			_canvas = cast Browser.document.createElement("canvas");
			_canvas.width = 1;
			_canvas.height = 1;
			_context = cast _canvas.getContext("2d", {willReadFrequently: true});
			if (_context == null) {
				_context = cast _canvas.getContext("2d");
			}
		}

		return _context;
	}

	private static function _createBitmapDataFromCanvas(width:Int, height:Int, shapingSettings:TextShapingSettings):BitmapData {
		var imageData = _context.getImageData(0, 0, width, height);
		var pixelData:UInt8Array = new UInt8Array(imageData.data.length);
		pixelData.set(cast imageData.data);

		var pixelCount:Int = Std.int(pixelData.length / 4);
		var readIndex:Int = 0;
		for (i in 0...pixelCount) {
			var red:Int = pixelData[readIndex];
			var green:Int = pixelData[readIndex + 1];
			var blue:Int = pixelData[readIndex + 2];
			var coverage:Float = (255 - Math.round((red + green + blue) / 3)) / 255.0;
			coverage = _clamp01(coverage);
			var coverageByte:Int = Std.int(Math.round(coverage * 255.0));

			pixelData[readIndex] = 0xFF;
			pixelData[readIndex + 1] = 0xFF;
			pixelData[readIndex + 2] = 0xFF;
			pixelData[readIndex + 3] = coverageByte;
			readIndex += 4;
		}

		GlyphMaskAdjuster.applyToRgbaAlpha(pixelData, width, height, shapingSettings);

		var buffer = new ImageBuffer(pixelData, width, height);
		buffer.premultiplied = false;
		buffer.transparent = true;

		var image = new Image(buffer, 0, 0, width, height, null, ImageType.DATA);
		image.transparent = true;
		return BitmapData.fromImage(image, true);
	}

	private static function _readMetric(metrics:Dynamic, fieldName:String, fallback:Float):Float {
		var value:Dynamic = Reflect.field(metrics, fieldName);
		return value == null ? fallback : value;
	}

	private static inline function _clamp01(value:Float):Float {
		if (value <= 0.0) {
			return 0.0;
		}
		if (value >= 1.0) {
			return 1.0;
		}
		return value;
	}
	#end

	private static function _createEmptyGlyph():RasterizedGlyph {
		return new RasterizedGlyph(new BitmapData(1, 1, true, 0x00000000), 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 0.0);
	}
}

