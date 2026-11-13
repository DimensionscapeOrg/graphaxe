package gx.text.engine;

import haxe.ds.StringMap;
import lime.text.Glyph;
import gx.text.Font;
import lime.text.harfbuzz.HB;
import lime.text.harfbuzz.HBBuffer;
import lime.text.harfbuzz.HBDirection;
import lime.text.harfbuzz.HBGlyphInfo;
import lime.text.harfbuzz.HBGlyphPosition;
import gx.text.engine.Html5TextShaper;

@:access(gx.text.Font)
@:access(gx.text.RichTextFormat)
final class TextShaper {
	private static inline var MAX_CACHE_SIZE:Int = 2048;
	private static var _harfbuzzBuffer:HBBuffer;
	private static var _shapeCacheBuckets:StringMap<ShapeCacheBucket>;
	private static var _shapeCacheSize:Int = 0;
	private static var _shapeCacheUsageTick:Int = 0;
	private static var _shapeCacheMostRecentlyUsed:ShapeCacheEntry;
	private static var _shapeCacheLeastRecentlyUsed:ShapeCacheEntry;

	private static inline function _getBuffer():HBBuffer {
		if (_harfbuzzBuffer == null) {
			_harfbuzzBuffer = new HBBuffer();
		}

		return _harfbuzzBuffer;
	}

	private static inline function _getShapeCacheBuckets():StringMap<ShapeCacheBucket> {
		if (_shapeCacheBuckets == null) {
			_shapeCacheBuckets = new StringMap();
		}

		return _shapeCacheBuckets;
	}

	private static function _shape(chars:String, format:RichTextFormat, shapingSettings:TextShapingSettings):HBBuffer {
		var buffer:HBBuffer = _getBuffer();
		buffer.reset();
		buffer.clusterLevel = CHARACTERS;
		#if cpp
		// Keep UTF-16 cluster offsets even when hxcpp stores a compact string.
		buffer.addUTF16(untyped __cpp__('(uintptr_t){0}', chars.wc_str()), chars.length, 0, -1);
		#else
		// Lime passes HashLink strings directly as UTF-16, without a copy or
		// conversion to UTF-8 byte offsets (which are not GX character indices).
		buffer.addString(chars, 0, -1);
		#end
		buffer.guessSegmentProperties();
		var requestedDirection = shapingSettings.resolveRequestedHarfbuzzDirection();
		if (requestedDirection != null) {
			buffer.direction = requestedDirection;
		}

		var hbFont = @:privateAccess format.__font.ensureHarfbuzzFontSize(format.__resolvedSize, shapingSettings);
		HB.shape(hbFont, buffer);

		return buffer;
	}

	private static function _createNewlineRun(format:RichTextFormat, shapingSettings:TextShapingSettings):GlyphRun {
		var position:HBGlyphPosition = new HBGlyphPosition();
		position.xAdvance = 0;
		var info:HBGlyphInfo = new HBGlyphInfo();
		info.cluster = 0;
		return new GlyphRun("\n", format, [-1], [position], [info], true, true, shapingSettings, null, shapingSettings.resolveFallbackRunDirection());
	}

	private static inline function _getStyleCacheKey(format:RichTextFormat, shapingSettings:TextShapingSettings):String {
		return format.__fontCacheKey + "|" + format.__resolvedSize + "|" + (format.kerning == true ? "1" : "0")
			+ "|" + (format.letterSpacing != null ? Std.string(format.letterSpacing) : "null")
			+ "|" + shapingSettings.cacheKey();
	}

	private static function _getShapeBucket(styleCacheKey:String, create:Bool = true):ShapeCacheBucket {
		var buckets = _getShapeCacheBuckets();
		var bucket = buckets.get(styleCacheKey);
		if (bucket == null && create) {
			bucket = new ShapeCacheBucket(styleCacheKey);
			buckets.set(styleCacheKey, bucket);
		}
		return bucket;
	}

	private static function _unlinkShapeCacheEntry(entry:ShapeCacheEntry):Void {
		if (entry == null) {
			return;
		}

		var previousEntry:ShapeCacheEntry = entry.previousEntry;
		var nextEntry:ShapeCacheEntry = entry.nextEntry;
		if (previousEntry != null) {
			previousEntry.nextEntry = nextEntry;
		} else if (_shapeCacheMostRecentlyUsed == entry) {
			_shapeCacheMostRecentlyUsed = nextEntry;
		}

		if (nextEntry != null) {
			nextEntry.previousEntry = previousEntry;
		} else if (_shapeCacheLeastRecentlyUsed == entry) {
			_shapeCacheLeastRecentlyUsed = previousEntry;
		}

		entry.previousEntry = null;
		entry.nextEntry = null;
	}

	private static function _linkShapeCacheEntryAsMostRecent(entry:ShapeCacheEntry):Void {
		if (entry == null) {
			return;
		}

		entry.previousEntry = null;
		entry.nextEntry = _shapeCacheMostRecentlyUsed;
		if (_shapeCacheMostRecentlyUsed != null) {
			_shapeCacheMostRecentlyUsed.previousEntry = entry;
		} else {
			_shapeCacheLeastRecentlyUsed = entry;
		}

		_shapeCacheMostRecentlyUsed = entry;
	}

	private static inline function _touchShapeCacheEntry(entry:ShapeCacheEntry):Void {
		if (entry == null) {
			return;
		}

		_shapeCacheUsageTick++;
		entry.lastUsedTick = _shapeCacheUsageTick;
		if (_shapeCacheMostRecentlyUsed == entry) {
			return;
		}

		_unlinkShapeCacheEntry(entry);
		_linkShapeCacheEntryAsMostRecent(entry);
	}

	private static function _evictLeastRecentlyUsedShape():Void {
		if (_shapeCacheSize <= 0 || _shapeCacheBuckets == null || _shapeCacheLeastRecentlyUsed == null) {
			return;
		}

		var oldestEntry:ShapeCacheEntry = _shapeCacheLeastRecentlyUsed;
		var oldestBucket:ShapeCacheBucket = oldestEntry.bucket;
		if (oldestBucket == null || oldestEntry.chars == null) {
			return;
		}

		_unlinkShapeCacheEntry(oldestEntry);
		if (oldestBucket.entries.remove(oldestEntry.chars)) {
			oldestBucket.entryCount--;
			_shapeCacheSize--;
			if (oldestBucket.entryCount <= 0) {
				_shapeCacheBuckets.remove(oldestBucket.styleCacheKey);
			}
		}
		oldestEntry.bucket = null;
	}

	private static function _rememberShape(styleCacheKey:String, chars:String, run:GlyphRun):Void {
		var bucket = _getShapeBucket(styleCacheKey);
		var cachedEntry = bucket.entries.get(chars);
		if (cachedEntry == null) {
			if (_shapeCacheSize >= MAX_CACHE_SIZE) {
				_evictLeastRecentlyUsedShape();
			}

			cachedEntry = new ShapeCacheEntry(
				bucket,
				chars,
				run.glyphs,
				run.metrics,
				run.info,
				run.width,
				run.glyphAdvances,
				run.glyphXOffsets,
				run.glyphYOffsets,
				run.charBoundaryPositions,
				run.compiledCharBoundaryPositions,
				run.direction
			);
			bucket.entries.set(chars, cachedEntry);
			bucket.entryCount++;
			_shapeCacheSize++;
		} else {
			cachedEntry.glyphs = run.glyphs;
			cachedEntry.metrics = run.metrics;
			cachedEntry.info = run.info;
			cachedEntry.width = run.width;
			cachedEntry.glyphAdvances = run.glyphAdvances;
			cachedEntry.glyphXOffsets = run.glyphXOffsets;
			cachedEntry.glyphYOffsets = run.glyphYOffsets;
			cachedEntry.charBoundaryPositions = run.charBoundaryPositions;
			cachedEntry.compiledCharBoundaryPositions = run.compiledCharBoundaryPositions;
			cachedEntry.direction = run.direction;
		}

		_touchShapeCacheEntry(cachedEntry);
	}

	private static inline function _buildCachedRun(chars:String, format:RichTextFormat, shapingSettings:TextShapingSettings, cached:ShapeCacheEntry):GlyphRun {
		var cachedRun:GlyphRun = new GlyphRun(chars, format, cached.glyphs, cached.metrics, cached.info, false, false, shapingSettings, null, cached.direction);
		cachedRun.applyCachedShape(cached.width, cached.glyphAdvances, cached.glyphXOffsets, cached.glyphYOffsets, cached.charBoundaryPositions,
			cached.compiledCharBoundaryPositions);
		return cachedRun;
	}

	private static function _shapeAndCache(chars:String, format:RichTextFormat, shapingSettings:TextShapingSettings, styleCacheKey:String):GlyphRun {
		#if (js && html5)
		var html5Run:GlyphRun = Html5TextShaper.shape(chars, format, shapingSettings);
		if (shapingSettings.cacheShapes) _rememberShape(styleCacheKey, chars, html5Run);
		return html5Run;
		#end

		var buffer:HBBuffer = _shape(chars, format, shapingSettings);
		var info:Array<HBGlyphInfo> = buffer.getGlyphInfo();
		var resolvedDirection:HBDirection = buffer.direction;
		if (resolvedDirection == HBDirection.INVALID) {
			resolvedDirection = shapingSettings.resolveFallbackRunDirection();
		}
		var glyphs:Array<Glyph> = [];
		if (info != null) {
			for (entry in info) {
				glyphs.push(new Glyph(entry.codepoint));
			}
		}
		var metrics:Array<HBGlyphPosition> = buffer.getGlyphPositions();
		var shapedRun:GlyphRun = new GlyphRun(chars, format, glyphs, metrics, info, false, true, shapingSettings, null, resolvedDirection);
		if (shapingSettings.cacheShapes) _rememberShape(styleCacheKey, chars, shapedRun);
		return shapedRun;
	}

	public static function shape(chars:String, format:RichTextFormat, ?shapingSettings:TextShapingSettings):GlyphRun {
		var resolvedShapingSettings:TextShapingSettings = TextShapingSettings.resolve(shapingSettings);
		if (chars == null || chars.length == 0) {
			return new GlyphRun("", format, [], [], [], false, false, resolvedShapingSettings);
		}

		if (chars == "\n") {
			return _createNewlineRun(format, resolvedShapingSettings);
		}

		var styleCacheKey:String = _getStyleCacheKey(format, resolvedShapingSettings);
		var bucket = resolvedShapingSettings.cacheShapes ? _getShapeBucket(styleCacheKey, false) : null;
		var cached:ShapeCacheEntry = bucket == null ? null : bucket.entries.get(chars);
		if (cached != null) {
			_touchShapeCacheEntry(cached);
			var cachedRun:GlyphRun = _buildCachedRun(chars, format, resolvedShapingSettings, cached);
			return cachedRun;
		}

		var shapedRun:GlyphRun = _shapeAndCache(chars, format, resolvedShapingSettings, styleCacheKey);
		return shapedRun;
	}

	public static function reshape(run:GlyphRun, ?shapingSettings:TextShapingSettings):GlyphRun {
		var resolvedShapingSettings:TextShapingSettings = TextShapingSettings.resolve(shapingSettings != null ? shapingSettings : run.shapingSettings);
		var shapedRun:GlyphRun = shape(run.chars, run.format, resolvedShapingSettings);
		run.info = shapedRun.info;
		run.glyphs = shapedRun.glyphs;
		run.metrics = shapedRun.metrics;
		run.isNewline = shapedRun.isNewline;
		run.shapingSettings = resolvedShapingSettings;
		// Preserve the shaped run's exact advances and boundaries. Rebuilding from
		// quantized metrics is stable on native targets, but on HTML5 it can smear
		// tiny width differences across the whole line after a middle edit.
		run.applyCachedShape(
			shapedRun.width,
			shapedRun.glyphAdvances,
			shapedRun.glyphXOffsets,
			shapedRun.glyphYOffsets,
			shapedRun.charBoundaryPositions,
			shapedRun.compiledCharBoundaryPositions
		);
		return run;
	}
}

private final class ShapeCacheBucket {
	public var styleCacheKey:String;
	public var entries:StringMap<ShapeCacheEntry>;
	public var entryCount:Int;

	public function new(styleCacheKey:String) {
		this.styleCacheKey = styleCacheKey;
		this.entries = new StringMap();
		this.entryCount = 0;
	}
}

private final class ShapeCacheEntry {
	public var bucket:ShapeCacheBucket;
	public var chars:String;
	public var lastUsedTick:Int;
	public var glyphs:Array<Glyph>;
	public var metrics:Array<HBGlyphPosition>;
	public var info:Array<HBGlyphInfo>;
	public var width:Float;
	public var glyphAdvances:Array<Float>;
	public var glyphXOffsets:Array<Float>;
	public var glyphYOffsets:Array<Float>;
	public var charBoundaryPositions:Array<Float>;
	public var compiledCharBoundaryPositions:Array<Float>;
	public var direction:HBDirection;
	public var previousEntry:ShapeCacheEntry;
	public var nextEntry:ShapeCacheEntry;

	public inline function new(bucket:ShapeCacheBucket, chars:String, glyphs:Array<Glyph>, metrics:Array<HBGlyphPosition>, info:Array<HBGlyphInfo>, width:Float, glyphAdvances:Array<Float>,
			glyphXOffsets:Array<Float>, glyphYOffsets:Array<Float>, charBoundaryPositions:Array<Float>,
			compiledCharBoundaryPositions:Array<Float>, direction:HBDirection) {
		this.bucket = bucket;
		this.chars = chars;
		this.lastUsedTick = 0;
		this.glyphs = glyphs;
		this.metrics = metrics;
		this.info = info;
		this.width = width;
		this.glyphAdvances = glyphAdvances;
		this.glyphXOffsets = glyphXOffsets;
		this.glyphYOffsets = glyphYOffsets;
		this.charBoundaryPositions = charBoundaryPositions;
		this.compiledCharBoundaryPositions = compiledCharBoundaryPositions;
		this.direction = direction;
		this.previousEntry = null;
		this.nextEntry = null;
	}
}
