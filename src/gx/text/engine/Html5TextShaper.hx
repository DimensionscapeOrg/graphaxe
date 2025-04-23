package gx.text.engine;

import haxe.ds.StringMap;
import lime.text.Glyph;
import lime.text.harfbuzz.HBDirection;
import lime.text.harfbuzz.HBGlyphInfo;
import lime.text.harfbuzz.HBGlyphPosition;
import gx.text.RichTextFormat;
import gx.text._internal.html5.Html5TextTools;

final class Html5TextShaper {
	private static var _charWidthCaches:StringMap<StringMap<Float>>;
	private static var _pairAdjustmentCaches:StringMap<StringMap<Float>>;

	private static inline function _getCharWidthCaches():StringMap<StringMap<Float>> {
		if (_charWidthCaches == null) {
			_charWidthCaches = new StringMap();
		}

		return _charWidthCaches;
	}

	private static inline function _getPairAdjustmentCaches():StringMap<StringMap<Float>> {
		if (_pairAdjustmentCaches == null) {
			_pairAdjustmentCaches = new StringMap();
		}

		return _pairAdjustmentCaches;
	}

	private static function _getWidthCache(cacheByStyleKey:StringMap<StringMap<Float>>, styleKey:String):StringMap<Float> {
		var cache:StringMap<Float> = cacheByStyleKey.get(styleKey);
		if (cache == null) {
			cache = new StringMap();
			cacheByStyleKey.set(styleKey, cache);
		}

		return cache;
	}

	private static function _measureCachedWidth(cache:StringMap<Float>, text:String):Float {
		var cachedWidth:Null<Float> = cache.get(text);
		if (cachedWidth != null) {
			return cachedWidth;
		}

		var measuredWidth:Float = Html5TextTools.measurePreparedTextWidth(text);
		cache.set(text, measuredWidth);
		return measuredWidth;
	}

	private static function _measureCachedPairAdjustment(cache:StringMap<Float>, previousChar:String, previousWidth:Float, currentChar:String, currentWidth:Float):Float {
		var pairKey:String = previousChar + currentChar;
		var cachedAdjustment:Null<Float> = cache.get(pairKey);
		if (cachedAdjustment != null) {
			return cachedAdjustment;
		}

		var pairWidth:Float = Html5TextTools.measurePreparedTextWidth(pairKey);
		var adjustment:Float = pairWidth - previousWidth - currentWidth;
		cache.set(pairKey, adjustment);
		return adjustment;
	}

	public static function shape(chars:String, format:RichTextFormat, ?shapingSettings:TextShapingSettings):GlyphRun {
		var resolvedShapingSettings:TextShapingSettings = TextShapingSettings.resolve(shapingSettings);
		if (chars == null || chars.length == 0) {
			return new GlyphRun("", format, [], [], [], false, false, resolvedShapingSettings, null, resolvedShapingSettings.resolveFallbackRunDirection());
		}

		if (chars == "\n") {
			var newlinePosition:HBGlyphPosition = new HBGlyphPosition();
			newlinePosition.xAdvance = 0;
			var newlineInfo:HBGlyphInfo = new HBGlyphInfo();
			newlineInfo.cluster = 0;
			newlineInfo.codepoint = 10;
			return new GlyphRun("\n", format, [new Glyph(10)], [newlinePosition], [newlineInfo], true, true, resolvedShapingSettings, null,
				resolvedShapingSettings.resolveFallbackRunDirection());
		}

		var glyphs:Array<Glyph> = [];
		var metrics:Array<HBGlyphPosition> = [];
		var info:Array<HBGlyphInfo> = [];
		var advances:Array<Float> = [];
		var xOffsets:Array<Float> = [];
		var yOffsets:Array<Float> = [];
		var boundaries:Array<Float> = [0.0];
		var cumulativeWidth:Float = 0.0;
		var styleKey:String = Html5TextTools.prepareTextMeasurement(format);
		var charWidthCache:StringMap<Float> = _getWidthCache(_getCharWidthCaches(), styleKey);
		var pairAdjustmentCache:StringMap<Float> = null;
		var kerningEnabled:Bool = format != null && format.kerning == true;
		if (kerningEnabled) {
			pairAdjustmentCache = _getWidthCache(_getPairAdjustmentCaches(), styleKey);
		}
		var previousChar:String = null;
		var previousCharWidth:Float = 0.0;

		for (i in 0...chars.length) {
			var currentChar:String = chars.charAt(i);
			var currentCharCode:Int = chars.charCodeAt(i);
			var charWidth:Float = _measureCachedWidth(charWidthCache, currentChar);
			var advance:Float = charWidth;
			if (kerningEnabled && previousChar != null && previousChar.length > 0) {
				advance += _measureCachedPairAdjustment(pairAdjustmentCache, previousChar, previousCharWidth, currentChar, charWidth);
			}

			cumulativeWidth += advance;
			// On HTML5, both the canvas raster path and embedded MSDF lookup are keyed
			// by Unicode codepoint, not a browser/native glyph index.
			var resolvedGlyphIndex:Int = currentCharCode;

			glyphs.push(new Glyph(resolvedGlyphIndex));

			var position:HBGlyphPosition = new HBGlyphPosition();
			position.xAdvance = Std.int(Math.round(advance * 64.0));
			position.yAdvance = 0;
			position.xOffset = 0;
			position.yOffset = 0;
			metrics.push(position);

			var glyphInfo:HBGlyphInfo = new HBGlyphInfo();
			glyphInfo.cluster = i;
			glyphInfo.codepoint = resolvedGlyphIndex;
			glyphInfo.mask = 0;
			info.push(glyphInfo);

			advances.push(advance);
			xOffsets.push(0.0);
			yOffsets.push(0.0);
			boundaries.push(cumulativeWidth);
			previousChar = currentChar;
			previousCharWidth = charWidth;
		}

		var requestedDirection:Null<HBDirection> = resolvedShapingSettings.resolveRequestedHarfbuzzDirection();
		var runDirection:HBDirection = requestedDirection == null ? resolvedShapingSettings.resolveFallbackRunDirection() : requestedDirection;
		var run:GlyphRun = new GlyphRun(chars, format, glyphs, metrics, info, false, false, resolvedShapingSettings, null, runDirection);
		run.applyCachedShape(cumulativeWidth, advances, xOffsets, yOffsets, boundaries, boundaries.copy());
		return run;
	}
}



