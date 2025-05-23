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
	public static inline var X_PHASE_BUCKET_COUNT:Int = 4;
	private static inline var GLYPH_PADDING_DEVICE:Int = 2;
	private static var _canvas:CanvasElement;
	private static var _context:CanvasRenderingContext2D;
	#end

	public static function resolveRasterPixelRatio(pixelRatio:Float):Float {
		#if !(js && html5)
		return pixelRatio;
		#else
		var resolvedPixelRatio:Float = pixelRatio;
		if (resolvedPixelRatio < 1.0 || Math.isNaN(resolvedPixelRatio)) {
			resolvedPixelRatio = 1.0;
		}
		// HTML5 canvas glyph rasterization becomes unstable at fractional backing scales.
		// Raster to the next whole-device scale, then let the runtime place and sample it.
		var roundedUpPixelRatio:Float = Math.ceil(resolvedPixelRatio);
		if (roundedUpPixelRatio > 0.0 && !Math.isNaN(roundedUpPixelRatio)) {
			resolvedPixelRatio = roundedUpPixelRatio;
		}

		return resolvedPixelRatio;
		#end
	}

	public static function rasterize(font:Font, glyph:Glyph, size:Int, pixelRatio:Float = 1.0, xPhaseBucket:Int = 0, xPhaseBucketCount:Int = 1,
			?shapingSettings:TextShapingSettings):RasterizedGlyph {
		#if !(js && html5)
		return null;
		#else
		var codepoint:Int = cast glyph;
		if (font == null || codepoint <= 32) {
			return _createEmptyGlyph();
		}

		var resolvedShapingSettings:TextShapingSettings = TextShapingSettings.resolve(shapingSettings);

		var resolvedPixelRatio:Float = resolveRasterPixelRatio(pixelRatio);

		var resolvedPhaseBucketCount:Int = xPhaseBucketCount <= 1 ? 1 : xPhaseBucketCount;
		var resolvedPhaseBucket:Int = xPhaseBucket % resolvedPhaseBucketCount;
		if (resolvedPhaseBucket < 0) {
			resolvedPhaseBucket += resolvedPhaseBucketCount;
		}

		var phaseOffsetDevice:Float = resolvedPhaseBucketCount <= 1 ? 0.0 : resolvedPhaseBucket / resolvedPhaseBucketCount;
		var glyphPaddingDevice:Int = GLYPH_PADDING_DEVICE + TextGlyphRasterizer.getAdditionalSceneAntialiasPadding();
		var paddingCss:Float = glyphPaddingDevice / resolvedPixelRatio;
		var context:CanvasRenderingContext2D = _getContext();
		context.font = _buildCssFont(font, size);
		context.textAlign = "left";
		context.textBaseline = "alphabetic";

		var glyphText:String = String.fromCharCode(codepoint);
		var metrics:Dynamic = context.measureText(glyphText);
		var advanceWidth:Float = _readMetric(metrics, "width", 0.0);
		var left:Float = _readMetric(metrics, "actualBoundingBoxLeft", 0.0);
		var right:Float = _readMetric(metrics, "actualBoundingBoxRight", advanceWidth > 0.0 ? advanceWidth : 0.0);
		var ascent:Float = _readMetric(metrics, "actualBoundingBoxAscent", size * 0.8);
		var descent:Float = _readMetric(metrics, "actualBoundingBoxDescent", size * 0.2);
		var visualWidth:Float = left + right;
		var visualHeight:Float = ascent + descent;
		if (visualWidth <= 0.01 || visualHeight <= 0.01) {
			return _createEmptyGlyph();
		}

		var originX:Float = paddingCss + left + (phaseOffsetDevice / resolvedPixelRatio);
		var baselineY:Float = paddingCss + ascent;
		var canvasWidth:Int = Std.int(Math.ceil(((visualWidth + (paddingCss * 2.0)) * resolvedPixelRatio) + 1.0));
		var canvasHeight:Int = Std.int(Math.ceil(((visualHeight + (paddingCss * 2.0)) * resolvedPixelRatio) + 1.0));
		if (canvasWidth < 1) {
			canvasWidth = 1;
		}
		if (canvasHeight < 1) {
			canvasHeight = 1;
		}

		_canvas.width = canvasWidth;
		_canvas.height = canvasHeight;
		context = _getContext();
		context.setTransform(1, 0, 0, 1, 0, 0);
		context.clearRect(0, 0, canvasWidth, canvasHeight);
		context.fillStyle = "#ffffff";
		context.fillRect(0, 0, canvasWidth, canvasHeight);
		context.setTransform(resolvedPixelRatio, 0, 0, resolvedPixelRatio, 0, 0);
		context.font = _buildCssFont(font, size);
		context.textAlign = "left";
		context.textBaseline = "alphabetic";
		context.globalCompositeOperation = "source-over";
		context.fillStyle = "#000000";
		context.fillText(glyphText, originX, baselineY);

		return new RasterizedGlyph(_createBitmapDataFromCanvas(canvasWidth, canvasHeight, resolvedShapingSettings), -originX, baselineY, 1.0 / resolvedPixelRatio,
			glyphPaddingDevice + phaseOffsetDevice, glyphPaddingDevice, visualWidth * resolvedPixelRatio, visualHeight * resolvedPixelRatio);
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

	private static function _buildCssFont(font:Font, size:Int):String {
		return Html5TextTools.getCssFontForResolvedFont(font.fontName, size, font.fontStyle);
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

