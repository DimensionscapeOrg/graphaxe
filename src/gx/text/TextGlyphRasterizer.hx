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
import haxe.ds.IntMap;
import haxe.io.Bytes;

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
	/** The widest stroke a glyph's outline tile is grown by, in pixels: the tile and its dilation grow with it. */
	public static inline var MAX_STROKE_RADIUS:Int = 8;

	// Disk kernels by raster radius (in 1/64 pixel): offsets and distances, nearest first
	private static var _strokeKernels:IntMap<Array<Float>> = new IntMap();

	/**
	 * A glyph's outline tile: its coverage grown by `radius` pixels, round and anti-aliased, so a stroke draws as one
	 * quad under the fill. The tile grows by the radius on every side and its offsets move out by as much, so it lines up
	 * with the fill drawn from the same raster. `glyph`'s bitmap is left as it is.
	 *
	 * The outline is solid out to `radius` past the glyph's edge and fades over the next pixel. The edge is found from
	 * the raster's own anti-aliasing: a pixel of coverage `a` puts the edge about `0.5 - a` past its center, so a pixel
	 * `d` away from it is covered by `radius + a - d`, the most of which, over the pixels in reach, is the outline.
	 */
	public static function stroke(glyph:RasterizedGlyph, radius:Float):RasterizedGlyph {
		var source:BitmapData = glyph.bitmapData;
		var scale:Float = glyph.renderScale > 0.0 ? glyph.renderScale : 1.0;
		// the radius is in layout pixels; a hi-DPI raster has more of its own
		var rasterRadius:Float = Math.min(radius, MAX_STROKE_RADIUS) / scale;
		if (source == null || rasterRadius <= 0.0) {
			return glyph;
		}

		var kernel:Array<Float> = _getStrokeKernel(rasterRadius);
		var pad:Int = Std.int(kernel[kernel.length - 1]);
		var width:Int = source.width, height:Int = source.height;
		var outWidth:Int = width + pad * 2, outHeight:Int = height + pad * 2;
		var pixels:Bytes = source.getPixels(source.rect);
		var alpha:Bytes = Bytes.alloc(width * height);
		for (i in 0...width * height) {
			alpha.set(i, pixels.get(i * 4 + 3));
		}

		var out:Bytes = Bytes.alloc(outWidth * outHeight * 4);
		var taps:Int = Std.int((kernel.length - 1) / 3);
		for (y in 0...outHeight) {
			var sourceY:Int = y - pad;
			for (x in 0...outWidth) {
				var sourceX:Int = x - pad;
				var best:Float = 0.0;
				var k:Int = 0;
				for (tap in 0...taps) {
					var sx:Int = sourceX + Std.int(kernel[k]);
					var sy:Int = sourceY + Std.int(kernel[k + 1]);
					var reach:Float = rasterRadius - kernel[k + 2];
					k += 3;
					// nearest first: once even a fully covered pixel this far away can't beat the best, none further can
					if (reach + 1.0 <= best) break;
					if (sx < 0 || sy < 0 || sx >= width || sy >= height) continue;
					var coverage:Int = alpha.get(sy * width + sx);
					if (coverage == 0) continue;
					var value:Float = reach + coverage / 255.0;
					if (value > best) {
						best = value;
						if (best >= 1.0) break;
					}
				}

				var index:Int = (y * outWidth + x) * 4;
				// white with straight alpha, as both rasterizers write glyphs: the stroke's color comes from the quad
				out.set(index, 0xFF);
				out.set(index + 1, 0xFF);
				out.set(index + 2, 0xFF);
				out.set(index + 3, Std.int(Math.round((best > 1.0 ? 1.0 : best) * 255.0)));
			}
		}

		var bitmap:BitmapData = BitmapData.fromBytes(outWidth, outHeight, out, true, false);
		return new RasterizedGlyph(bitmap, glyph.offsetX - pad * scale, glyph.offsetY + pad * scale, glyph.renderScale, glyph.inkOffsetX + pad,
			glyph.inkOffsetY + pad, glyph.inkWidth, glyph.inkHeight);
	}

	/** Taps as (dx, dy, distance) triples, nearest first, within a pixel past the radius; then the padding they need. */
	private static function _getStrokeKernel(rasterRadius:Float):Array<Float> {
		var key:Int = Math.round(rasterRadius * 64.0);
		var kernel:Array<Float> = _strokeKernels.get(key);
		if (kernel != null) {
			return kernel;
		}

		var pad:Int = Math.ceil(rasterRadius + 1.0) - 1;
		var taps:Array<{dx:Int, dy:Int, distance:Float}> = [];
		for (dy in -pad...pad + 1) {
			for (dx in -pad...pad + 1) {
				var distance:Float = Math.sqrt(dx * dx + dy * dy);
				if (distance < rasterRadius + 1.0) {
					taps.push({dx: dx, dy: dy, distance: distance});
				}
			}
		}

		taps.sort((a, b) -> a.distance < b.distance ? -1 : (a.distance > b.distance ? 1 : 0));
		kernel = [];
		for (tap in taps) {
			kernel.push(tap.dx);
			kernel.push(tap.dy);
			kernel.push(tap.distance);
		}
		kernel.push(pad);
		_strokeKernels.set(key, kernel);
		return kernel;
	}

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
		var image:Image = _renderNativeGlyph(font, glyph, size * pixelRatio, shapingSettings, subpixelX);
		_applyNativeGlyphMaskAdjustments(image, shapingSettings);
		return _createNativeRasterizedGlyph(image, pixelRatio);
		#end
	}

	private static function _createNativeRasterizedGlyph(image:Image, pixelRatio:Float):RasterizedGlyph {
		var renderScale:Float = 1.0 / pixelRatio;
		if (image == null) {
			return new RasterizedGlyph(new BitmapData(1, 1, true, 0x00000000), 0.0, 0.0, renderScale, 0.0, 0.0, 0.0, 0.0);
		}

		var nativeGlyphPadding:Int = getNativeGlyphPadding();
		var sourceBitmap:BitmapData = BitmapData.fromImage(image, false);
		var sourceWidth:Int = sourceBitmap.width;
		var sourceHeight:Int = sourceBitmap.height;
		if (nativeGlyphPadding <= 0) {
			return new RasterizedGlyph(sourceBitmap, image.x * renderScale, image.y * renderScale, renderScale, 0.0, 0.0, sourceWidth, sourceHeight);
		}

		var paddedBitmap = new BitmapData(sourceWidth + (nativeGlyphPadding * 2), sourceHeight + (nativeGlyphPadding * 2), true, 0x00000000);
		paddedBitmap.copyPixels(sourceBitmap, sourceBitmap.rect, new Point(nativeGlyphPadding, nativeGlyphPadding), true);
		sourceBitmap.dispose();
		// Extra atlas padding is compensated in the draw offset so glyph placement still follows shaped advances.
		return new RasterizedGlyph(paddedBitmap, (image.x - nativeGlyphPadding) * renderScale, (image.y + nativeGlyphPadding) * renderScale, renderScale,
			nativeGlyphPadding, nativeGlyphPadding, sourceWidth, sourceHeight);
	}

	private static function _resolveCurrentSceneAntialiasMode():AntialiasMode {
		var runtime:GraphaxeRuntime = GraphaxeRuntime.current;
		return runtime != null ? runtime.antialiasMode : AntialiasMode.OFF;
	}

	/** Renders a glyph `pixels` large. */
	private static function _renderNativeGlyph(font:Font, glyph:Glyph, pixels:Float, ?shapingSettings:TextShapingSettings, subpixelX:Float = 0.0):Image {
		var limeFont:LimeFont = @:privateAccess font._font;
		var loadFlags:Int = TextShapingSettings.resolve(shapingSettings).resolveNativeGlyphLoadFlags();
		var whole:Int = Math.round(pixels);
		if (Math.abs(pixels - whole) < 1.0 / 128.0) {
			return limeFont.renderGlyphWithLoadFlags(glyph, whole, Font.TEXT_DPI, loadFlags, subpixelX);
		}

		// Lime takes a whole number of points, 72 of which are a pixel at one dot an inch.
		return limeFont.renderGlyphWithLoadFlags(glyph, Math.round(pixels * 72.0), 1, loadFlags, subpixelX);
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
