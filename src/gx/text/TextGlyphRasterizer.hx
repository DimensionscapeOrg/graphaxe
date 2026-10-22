package gx.text;

import gx.rendering.AntialiasMode;
import gx.runtime.GraphaxeRuntime;
import lime.graphics.Image;
import lime.text.Glyph;
import lime.text.Font as LimeFont;
import lime.utils.UInt8Array;
import gx.text.engine.GlyphMaskAdjuster;
import gx.display.BitmapData;
import gx.math.Point;
import gx.text.engine.TextShapingSettings;
import gx.text._internal.html5.Html5GlyphRasterizer;

@:dox(hide)
class RasterizedGlyph {
	public var bitmapData:BitmapData;
	public var offsetX:Float;
	public var offsetY:Float;
	public var renderScale:Float;
	public var inkOffsetX:Float;
	public var inkOffsetY:Float;
	public var inkWidth:Float;
	public var inkHeight:Float;

	public function new(bitmapData:BitmapData, offsetX:Float, offsetY:Float, renderScale:Float, inkOffsetX:Float = 0.0, inkOffsetY:Float = 0.0,
			inkWidth:Float = -1.0, inkHeight:Float = -1.0) {
		this.bitmapData = bitmapData;
		this.offsetX = offsetX;
		this.offsetY = offsetY;
		this.renderScale = renderScale;
		this.inkOffsetX = inkOffsetX;
		this.inkOffsetY = inkOffsetY;
		this.inkWidth = inkWidth;
		this.inkHeight = inkHeight;
	}
}

@:access(gx.text.Font)
@:dox(hide)
final class TextGlyphRasterizer {
	private static inline var NATIVE_GLYPH_PADDING:Int = 3;

	public static function getSceneAntialiasRasterProfileKey(?mode:AntialiasMode):Int {
		var resolvedMode:AntialiasMode = mode != null ? mode : _resolveCurrentSceneAntialiasMode();
		return switch (resolvedMode) {
			case MSAA(samples): samples > 1 ? samples : 0;
			default: 0;
		};
	}

	public static function getAdditionalSceneAntialiasPadding(?mode:AntialiasMode):Int {
		var profileKey:Int = getSceneAntialiasRasterProfileKey(mode);
		if (profileKey <= 1) {
			return 0;
		}

		return 1 + Std.int(Math.round(Math.log(profileKey) / Math.log(2.0)));
	}

	public static function getNativeGlyphPadding(?mode:AntialiasMode):Int {
		return NATIVE_GLYPH_PADDING + getAdditionalSceneAntialiasPadding(mode);
	}

	public static function rasterize(font:Font, glyph:Glyph, size:Int, pixelRatio:Float = 1.0, xPhaseBucket:Int = 0, xPhaseBucketCount:Int = 1,
			?shapingSettings:TextShapingSettings):RasterizedGlyph {
		#if (js && html5)
		return Html5GlyphRasterizer.rasterize(font, glyph, size, pixelRatio, xPhaseBucket, xPhaseBucketCount, shapingSettings);
		#else
		// a phase shifts the outline by part of a pixel, for a glyph drawn at a whole pixel
		var subpixelX:Float = xPhaseBucketCount > 1 ? xPhaseBucket / xPhaseBucketCount : 0.0;
		var image:Image = _renderNativeGlyph(font, glyph, size, shapingSettings, subpixelX);
		_applyNativeGlyphMaskAdjustments(image, shapingSettings);
		return _createNativeRasterizedGlyph(image);
		#end
	}

	private static function _createNativeRasterizedGlyph(image:Image):RasterizedGlyph {
		if (image == null) {
			return new RasterizedGlyph(new BitmapData(1, 1, true, 0x00000000), 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 0.0);
		}

		var nativeGlyphPadding:Int = getNativeGlyphPadding();
		var sourceBitmap:BitmapData = BitmapData.fromImage(image, false);
		var sourceWidth:Int = sourceBitmap.width;
		var sourceHeight:Int = sourceBitmap.height;
		if (nativeGlyphPadding <= 0) {
			return new RasterizedGlyph(sourceBitmap, image.x, image.y, 1.0, 0.0, 0.0, sourceWidth, sourceHeight);
		}

		var paddedBitmap = new BitmapData(sourceWidth + (nativeGlyphPadding * 2), sourceHeight + (nativeGlyphPadding * 2), true, 0x00000000);
		paddedBitmap.copyPixels(sourceBitmap, sourceBitmap.rect, new Point(nativeGlyphPadding, nativeGlyphPadding), true);
		sourceBitmap.dispose();
		// Extra atlas padding is compensated in the draw offset so glyph placement still follows shaped advances.
		return new RasterizedGlyph(paddedBitmap, image.x - nativeGlyphPadding, image.y + nativeGlyphPadding, 1.0, nativeGlyphPadding, nativeGlyphPadding, sourceWidth,
			sourceHeight);
	}

	private static function _resolveCurrentSceneAntialiasMode():AntialiasMode {
		var runtime:GraphaxeRuntime = GraphaxeRuntime.current;
		return runtime != null ? runtime.antialiasMode : AntialiasMode.OFF;
	}

	private static function _renderNativeGlyph(font:Font, glyph:Glyph, size:Int, ?shapingSettings:TextShapingSettings, subpixelX:Float = 0.0):Image {
		var limeFont:LimeFont = @:privateAccess font._font;
		var resolvedShapingSettings:TextShapingSettings = TextShapingSettings.resolve(shapingSettings);
		return limeFont.renderGlyphWithLoadFlags(glyph, size, Font.TEXT_DPI, resolvedShapingSettings.resolveNativeGlyphLoadFlags(), subpixelX);
	}

	private static function _applyNativeGlyphMaskAdjustments(image:Image, ?shapingSettings:TextShapingSettings):Void {
		if (image == null) {
			return;
		}

		var resolvedShapingSettings:TextShapingSettings = TextShapingSettings.resolve(shapingSettings);
		if (!resolvedShapingSettings.usesNativeGlyphMaskAdjustment()) {
			return;
		}

		var pixelData:UInt8Array = image.data;
		if (pixelData == null) {
			return;
		}

		if (GlyphMaskAdjuster.applyToRgbaAlpha(pixelData, image.width, image.height, resolvedShapingSettings)) {
			image.buffer.data = pixelData;
			image.dirty = true;
		}
	}
}
