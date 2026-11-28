package gx.text;

import StringTools;
import gx.errors.ArgumentError;
import gx.errors.LookupError;
import gx.textures.TextureTree;
import gx.text.FontAtlas.GlyphRenderInfo;
import gx.text._internal.EmbeddedMsdfFontData;
import gx.text._internal.FontFileNames;
import gx.text._internal.SystemFontFace;
import lime.text.Glyph;
import haxe.io.Bytes;
import lime.text.Font as LimeFont;
import gx.text.engine.TextEngine;
import lime.text.harfbuzz.HBFTFont;
import lime.utils.Assets;
import lime.utils.AssetType;
import gx.text.engine.TextShapingSettings;
#if sys
import lime.system.System;
import sys.FileSystem;
#end

@:access(gx.text.engine.TextEngine)
@:allow(gx.text.RichTextFormat)
@:allow(gx.text._internal.TextBackendTools)
/**
 * Resolved font source used by Graphaxe text shaping and glyph caching.
 *
 * This type can represent embedded assets, runtime-loaded fonts, or device-font fallbacks.
 */
final class Font{
    /** Text shaping DPI used when sizing Lime fonts. */
    public static inline var TEXT_DPI:Int = 72;
    /** Regular font-style identifier. */
    public static inline var FONT_STYLE_REGULAR:String = "regular";
    /** Bold font-style identifier. */
    public static inline var FONT_STYLE_BOLD:String = "bold";
    /** Italic font-style identifier. */
    public static inline var FONT_STYLE_ITALIC:String = "italic";
    /** Bold-italic font-style identifier. */
    public static inline var FONT_STYLE_BOLD_ITALIC:String = "boldItalic";
    /** Embedded font-source identifier. */
    public static inline var FONT_TYPE_EMBEDDED:String = "embedded";
    /** Device font-source identifier. */
    public static inline var FONT_TYPE_DEVICE:String = "device";
    /** Default fallback family name. */
    public static inline var DEFAULT_FONT_NAME:String = "Times New Roman";
    /** Default generic font alias. */
    public static inline var DEFAULT_GENERIC_ALIAS:String = "_serif";
    /** Common UI characters useful for glyph-cache prewarming. */
    public static var COMMON_UI_PREWARM_CHARACTERS(get, never):String;
    /** Common accented Latin characters useful for glyph-cache prewarming. */
    public static var COMMON_LATIN_ACCENT_PREWARM_CHARACTERS(get, never):String;
    private static inline var DEFAULT_FONT_ASSET_ID:String = "fonts/Times New Roman.ttf";
    private static inline var DEFAULT_FONT_FILE_PATH:String = "C:\\WINDOWS\\FONTS\\TIMES.ttf";
    private static var _registeredFontsByName:Map<String, Font>;
    private static var _registeredFontsByAssetId:Map<String, Font>;
    /** The system's fonts by every name they answer to, each loaded only once it's asked for. */
    private static var _systemFacesByName:Map<String, SystemFontFace>;
    private static var _resolvedFontRequests:Map<String, Font>;

    /**
     * Converts a four-character tag to its HarfBuzz integer form.
     *
     * @param tag Four-character tag.
     * @return Integer tag value.
     */
    public static function HB_TAG(tag:String):Int {
        if (tag.length != 4) throw new ArgumentError('Tag must be exactly 4 characters long');
    
        return (tag.charCodeAt(0) << 24) |
               (tag.charCodeAt(1) << 16) |
               (tag.charCodeAt(2) << 8) |
               tag.charCodeAt(3);
    }

    /**
     * Creates an embedded font from raw bytes.
     *
     * @param bytes Font bytes.
     * @return Resolved font wrapper.
     */
    public static function fromBytes(bytes:Bytes):Font{
        var font:Font = new Font();
        font._font = LimeFont.fromBytes(bytes);
        font._sourceBytes = bytes;
        font.setup(FONT_TYPE_EMBEDDED, "bytes", true, null, null);
        return font;
    }

    /**
     * Resolves an embedded font directly from an asset id.
     *
     * @param assetId Font asset id.
     * @return Resolved font, or `null` when the asset does not exist.
     */
    public static function fromAssetId(assetId:String):Font {
        if (assetId == null || assetId.length == 0 || !Assets.exists(assetId, AssetType.FONT)) {
            return null;
        }

        return resolveFontRequest(assetId, false, false);
    }

    public static function fromLimeFont(limeFont:LimeFont, ?fontType:String, ?sourceKind:String, ?usesCompiledFontMetricsSource:Bool,
            ?cacheKey:String, ?sourceReference:String):Font{
        var font:Font = new Font();
        font._font = limeFont;
        font.setup(fontType, sourceKind, usesCompiledFontMetricsSource, cacheKey, sourceReference);
        return font;
    }

    #if (js && html5)
    private static function fromHtml5DeviceFont(fontName:String, fontStyle:String, sourceKind:String, cacheKey:String):Font {
        var font:Font = new Font();
        font.setupSynthetic(FONT_TYPE_DEVICE, sourceKind, fontName, fontStyle, false, cacheKey, null);
        return font;
    }
    #end

    /**
     * Enumerates registered fonts and optionally device fonts.
     *
     * @param enumerateDeviceFonts Whether device fonts should also be included. Each is then loaded, with its whole file
     *     in memory on Windows: hundreds of megabytes for all the system has.
     * @return Resolved font list.
     */
    public static function enumerateFonts(enumerateDeviceFonts:Bool = false):Array<Font> {
        ensureRegisteredFonts();

        #if (js && html5)
        enumerateDeviceFonts = false;
        #end

        var result:Array<Font> = [];
        var seenCacheKeys:Map<String, Bool> = [];
        if (_registeredFontsByName != null) {
            for (font in _registeredFontsByName) {
                _appendUniqueEnumeratedFont(result, seenCacheKeys, font);
            }
        }

        if (enumerateDeviceFonts) {
            ensureSystemFonts();
            for (face in _systemFacesByName) {
                _appendUniqueEnumeratedFont(result, seenCacheKeys, _loadSystemFace(face));
            }
        }

        return result;
    }

    /**
     * Registers a font for later lookup by name.
     *
     * @param font Font instance, Lime/OpenFL font object, or compatible font class.
     */
    public static function registerFont(font:Dynamic):Void {
        ensureRegisteredFonts();

        var registeredFont:Font = _coerceRegisteredFont(font);
        if (registeredFont == null) {
            throw new ArgumentError("gx.text.Font.registerFont expected a Font, lime/openfl font instance, or font class with a zero-argument constructor");
        }

        _registerNamedFont(_registeredFontsByName, registeredFont);
        _clearResolvedFontRequestCache();
    }

    public static function isRuntimeLoadedSource(source:String):Bool {
        if (source == null || source.length == 0) {
            return false;
        }

        if (isAbsoluteFontPath(source)) {
            return true;
        }

        if (Assets.exists(source, AssetType.FONT)) {
            return true;
        }

        if (resolveRegisteredFont(source, false, false) != null) {
            return true;
        }

        #if sys
        if (FileSystem.exists(source)) {
            return true;
        }
        #end

        return false;
    }

    public static function usesCompiledMetricsSource(source:String):Bool {
        if (source == null || StringTools.trim(source).length == 0) {
            return false;
        }

        if (Assets.exists(source, AssetType.FONT)) {
            return true;
        }

        return resolveRegisteredFont(source, false, false) != null;
    }

    /**
     * Resolves a font source and style request.
     *
     * @param source Font source, asset id, file path, alias, or family name.
     * @param bold Whether bold styling is requested.
     * @param italic Whether italic styling is requested.
     * @return Resolved font.
     */
    public static function resolve(source:String, bold:Bool = false, italic:Bool = false):Font {
        return resolveFontRequest(source, bold, italic);
    }

    /**
     * Prewarms glyphs for a font request.
     *
     * @param source Font source to resolve.
     * @param size Requested font size.
     * @param characters Characters to prewarm.
     * @param bold Whether bold styling is requested.
     * @param italic Whether italic styling is requested.
     * @param shapingSettings Optional shaping settings.
     * @param pixelRatio Rasterization pixel ratio.
     * @param xPhaseBucketCount Horizontal phase bucket count.
     * @param pin Whether the request should stay pinned.
     * @param requestKey Optional pin key.
     * @return Resolved font, or `null` when resolution failed.
     */
    public static function prewarmRequest(source:String, size:Int, characters:String = null, bold:Bool = false, italic:Bool = false,
            ?shapingSettings:TextShapingSettings, pixelRatio:Float = 1.0, xPhaseBucketCount:Int = -1, pin:Bool = true, requestKey:String = null):Font {
        var font:Font = resolve(source, bold, italic);
        if (font != null) {
            font.prewarmCharacters(size, characters, shapingSettings, pixelRatio, xPhaseBucketCount, pin, requestKey);
        } else if (pin && requestKey != null && requestKey.length > 0) {
            GlyphCacheManager.releasePinnedRequest(requestKey);
        }

        return font;
    }

    public static function prewarmRequestCharacterList(source:String, size:Int, characters:Array<String>, bold:Bool = false, italic:Bool = false,
            ?shapingSettings:TextShapingSettings, pixelRatio:Float = 1.0, xPhaseBucketCount:Int = -1, pin:Bool = true, requestKey:String = null):Font {
        return prewarmRequest(source, size, _joinCharacters(characters), bold, italic, shapingSettings, pixelRatio, xPhaseBucketCount, pin, requestKey);
    }

    public static function prewarmRequestCharCodes(source:String, size:Int, charCodes:Array<Int>, bold:Bool = false, italic:Bool = false,
            ?shapingSettings:TextShapingSettings, pixelRatio:Float = 1.0, xPhaseBucketCount:Int = -1, pin:Bool = true, requestKey:String = null):Font {
        return prewarmRequest(source, size, _charCodesToString(charCodes), bold, italic, shapingSettings, pixelRatio, xPhaseBucketCount, pin, requestKey);
    }

    public static function releasePrewarm(requestKey:String):Void {
        GlyphCacheManager.releasePinnedRequest(requestKey);
    }

    public static function releasePrewarmByPrefix(prefix:String):Void {
        GlyphCacheManager.releasePinnedRequestsByPrefix(prefix);
    }

    #if telemetry
    /** The font files that are in memory, for the profiler. */
    @:dox(hide)
    public static function __loadedFiles():Array<{name:String, bytes:Float}> {
        var files:Array<{name:String, bytes:Float}> = [];
        #if sys
        var seen:Map<String, Bool> = [];
        function add(font:Font):Void {
            if (font == null || font._sourceReference == null || seen.exists(font._sourceReference)) {
                return;
            }
            seen.set(font._sourceReference, true);
            try {
                if (FileSystem.exists(font._sourceReference)) {
                    files.push({name: haxe.io.Path.withoutDirectory(font._sourceReference), bytes: FileSystem.stat(font._sourceReference).size});
                }
            } catch (_:Dynamic) {}
        }
        if (_systemFacesByName != null) {
            for (face in _systemFacesByName) {
                add(face.font);
            }
        }
        for (fonts in [_registeredFontsByName, _resolvedFontRequests]) {
            if (fonts != null) {
                for (font in fonts) {
                    add(font);
                }
            }
        }
        #end
        return files;
    }
    #end

    public static function resetAllGlyphAtlases():Void {
        var seenFonts:Map<String, Bool> = [];
        _resetGlyphAtlasesInMap(_registeredFontsByName, seenFonts);
        _resetGlyphAtlasesInMap(_registeredFontsByAssetId, seenFonts);
        if (_systemFacesByName != null) {
            for (face in _systemFacesByName) {
                _resetGlyphAtlas(face.font, seenFonts);
            }
        }
        _resetGlyphAtlasesInMap(_resolvedFontRequests, seenFonts);
    }

    public static function get_COMMON_UI_PREWARM_CHARACTERS():String {
        return GlyphCacheManager.COMMON_UI_CHARACTERS;
    }

    public static function get_COMMON_LATIN_ACCENT_PREWARM_CHARACTERS():String {
        return GlyphCacheManager.COMMON_LATIN_ACCENT_CHARACTERS;
    }

    private static function resolveFontRequest(source:String, bold:Bool, italic:Bool):Font {
        var trimmedSource:String = source == null ? "" : StringTools.trim(source);
        var lookupSource:String = trimmedSource.length == 0 ? DEFAULT_GENERIC_ALIAS : trimmedSource;
        var requestCacheKey:String = _buildResolvedFontRequestCacheKey(lookupSource, bold, italic);
        var resolvedRequestCache:Map<String, Font> = _getResolvedFontRequestCache();
        if (resolvedRequestCache.exists(requestCacheKey)) {
            return resolvedRequestCache.get(requestCacheKey);
        }

        var embeddedDefaultFont:Font = resolveEmbeddedDefaultFontForRequest(lookupSource);
        if (embeddedDefaultFont != null) {
            return _rememberResolvedFontRequest(requestCacheKey, embeddedDefaultFont);
        }

        if (Assets.exists(lookupSource, AssetType.FONT)) {
            var assetFont:LimeFont = cast Assets.getFont(lookupSource);
            if (assetFont != null) {
                return _rememberResolvedFontRequest(requestCacheKey,
                    resolveVariableStyle(fromLimeFont(assetFont, FONT_TYPE_EMBEDDED, "assetId", true, buildResolvedFontCacheKey(assetFont, lookupSource, "assetId"), lookupSource), bold, italic));
            }
        }

        var fileFont:Font = resolveFileFont(lookupSource);
        if (fileFont != null) {
            return _rememberResolvedFontRequest(requestCacheKey, resolveVariableStyle(fileFont, bold, italic));
        }

        // An explicit source names one face. A missing or not-yet-loaded asset
        // is unresolved, not a request to search device families. In
        // particular, never cache a substitute under an asset path: a later
        // lookup must be able to see the font when its library becomes ready.
        if (isExplicitFontSource(lookupSource)) {
            return null;
        }

		var registeredFont:Font = resolveRegisteredFont(lookupSource, bold, italic);
		if (registeredFont != null) {
			return _rememberResolvedFontRequest(requestCacheKey, resolveVariableStyle(registeredFont, bold, italic));
		}

		var genericAliasFont:Font = resolveGenericAlias(lookupSource, bold, italic);
		if (genericAliasFont != null) {
			return _rememberResolvedFontRequest(requestCacheKey, resolveVariableStyle(genericAliasFont, bold, italic));
		}

		var systemFont:Font = resolveSystemFont(lookupSource, bold, italic);
		if (systemFont != null) {
			return _rememberResolvedFontRequest(requestCacheKey, resolveVariableStyle(systemFont, bold, italic));
		}

        #if (js && html5)
        var html5DeviceFont:Font = resolveHtml5DeviceFont(lookupSource, bold, italic);
        if (html5DeviceFont != null) {
            return _rememberResolvedFontRequest(requestCacheKey, html5DeviceFont);
        }
        #end

        return _rememberResolvedFontRequest(requestCacheKey, resolveFallbackFont(source));
    }

    private static function resolveFallbackFont(source:String):Font {
        var embeddedDefaultFont:Font = resolveEmbeddedDefaultFont();
        if (embeddedDefaultFont != null) {
            return embeddedDefaultFont;
        }

        #if sys
        if (FileSystem.exists(DEFAULT_FONT_FILE_PATH)) {
            var defaultFileFont:LimeFont = LimeFont.fromFile(DEFAULT_FONT_FILE_PATH);
            if (defaultFileFont != null) {
                return fromLimeFont(defaultFileFont, FONT_TYPE_DEVICE, "defaultFile", false,
                    buildResolvedFontCacheKey(defaultFileFont, DEFAULT_FONT_FILE_PATH, "defaultFile"), DEFAULT_FONT_FILE_PATH);
            }
        }
        #end

        var defaultGenericFont:Font = resolveGenericAlias(DEFAULT_GENERIC_ALIAS, false, false);
        if (defaultGenericFont != null) {
            return defaultGenericFont;
        }

        var defaultSystemFont:Font = resolveSystemFont(DEFAULT_FONT_NAME, false, false);
        if (defaultSystemFont != null) {
            return defaultSystemFont;
        }

        var availableFont:Font = resolveAnyAvailableFont();
        if (availableFont != null) {
            return availableFont;
        }

        throw new LookupError('Unable to resolve font "${source}"');
    }

    private static function resolveEmbeddedDefaultFontForRequest(source:String):Font {
        var normalizedSource:String = normalizeFontLookupKey(source);
        if (normalizedSource != normalizeFontLookupKey(DEFAULT_FONT_NAME)
            && normalizedSource != normalizeFontLookupKey(DEFAULT_GENERIC_ALIAS)
            && normalizedSource != normalizeFontLookupKey(DEFAULT_FONT_ASSET_ID)) {
            return null;
        }

        return resolveEmbeddedDefaultFont();
    }

    private static function resolveEmbeddedDefaultFont():Font {
        if (!Assets.exists(DEFAULT_FONT_ASSET_ID, AssetType.FONT)) {
            return null;
        }

        var defaultAssetFont:LimeFont = cast Assets.getFont(DEFAULT_FONT_ASSET_ID);
        if (defaultAssetFont == null) {
            return null;
        }

        return fromLimeFont(defaultAssetFont, FONT_TYPE_EMBEDDED, "defaultAsset", true,
            buildResolvedFontCacheKey(defaultAssetFont, DEFAULT_FONT_ASSET_ID, "defaultAsset"), DEFAULT_FONT_ASSET_ID);
    }

    /** Resolved font family or face name. */
    public var fontName(default, null):String;
    /** Resolved style identifier. */
    public var fontStyle(default, null):String;
    /** Source type identifier such as `embedded` or `device`. */
    public var fontType(default, null):String;
    /** Optional managed CPU tree for raster glyph pages. Set before caching/prewarming this font. */
    public var glyphTextureTree(get, set):TextureTree;

    private function get_glyphTextureTree():TextureTree {
        return _fontAtlas != null ? _fontAtlas.textureTree : null;
    }

    private function set_glyphTextureTree(value:TextureTree):TextureTree {
        if (_fontAtlas == null) throw new gx.errors.StateError("Resolve the font before configuring glyph residency.");
        return _fontAtlas.setTextureTree(value);
    }

    private var _font:LimeFont;
    private var _sourceBytes:Bytes;
    private var _fontAtlas:FontAtlas;
    private var _harfbuzzFont:HBFTFont;
    private var _harfbuzzFontSize:Int = -1;
    private var _embeddedMsdfData:EmbeddedMsdfFontData;
    private var _embeddedMsdfLookupAttempted:Bool = false;
    private var _sourceKind:String;
    private var _sourceReference:String;
    private var _usesCompiledFontMetricsSource:Bool;
    private var _cacheKey:String;

    /** Creates an empty font wrapper. Prefer the static constructors for normal use. */
    public function new(){}

    /** Prewarms glyphs on this resolved font instance. */
    public function prewarmCharacters(size:Int, characters:String = null, ?shapingSettings:TextShapingSettings, pixelRatio:Float = 1.0,
            xPhaseBucketCount:Int = -1, pin:Bool = true, requestKey:String = null):Void {
        GlyphCacheManager.prewarmFontCharacters(this, size, characters, shapingSettings, pixelRatio, xPhaseBucketCount, pin, requestKey);
    }

    /** Prewarms glyphs from a list of strings on this font instance. */
    public function prewarmCharacterList(size:Int, characters:Array<String>, ?shapingSettings:TextShapingSettings, pixelRatio:Float = 1.0,
            xPhaseBucketCount:Int = -1, pin:Bool = true, requestKey:String = null):Void {
        prewarmCharacters(size, _joinCharacters(characters), shapingSettings, pixelRatio, xPhaseBucketCount, pin, requestKey);
    }

    /** Prewarms glyphs from a list of character codes on this font instance. */
    public function prewarmCharCodes(size:Int, charCodes:Array<Int>, ?shapingSettings:TextShapingSettings, pixelRatio:Float = 1.0,
            xPhaseBucketCount:Int = -1, pin:Bool = true, requestKey:String = null):Void {
        prewarmCharacters(size, _charCodesToString(charCodes), shapingSettings, pixelRatio, xPhaseBucketCount, pin, requestKey);
    }

    /** Prewarms the common UI character set on this font instance. */
    public function prewarmCommonUi(size:Int, ?shapingSettings:TextShapingSettings, pixelRatio:Float = 1.0, xPhaseBucketCount:Int = -1,
            pin:Bool = true, requestKey:String = null):Void {
        prewarmCharacters(size, GlyphCacheManager.COMMON_UI_CHARACTERS, shapingSettings, pixelRatio, xPhaseBucketCount, pin, requestKey);
    }

    /** Prewarms the common accented Latin character set on this font instance. */
    public function prewarmCommonLatinAccents(size:Int, ?shapingSettings:TextShapingSettings, pixelRatio:Float = 1.0, xPhaseBucketCount:Int = -1,
            pin:Bool = true, requestKey:String = null):Void {
        prewarmCharacters(size, GlyphCacheManager.COMMON_LATIN_ACCENT_CHARACTERS, shapingSettings, pixelRatio, xPhaseBucketCount, pin, requestKey);
    }

    private function setup(fontType:String, sourceKind:String, usesCompiledFontMetricsSource:Bool, cacheKey:String, sourceReference:String):Void{
        var resolvedFontName:String = getResolvedFontName(_font);
        var resolvedFontStyle:String = getResolvedFontStyle(_font, resolvedFontName);
        this.setupSynthetic(fontType, sourceKind, resolvedFontName, resolvedFontStyle, usesCompiledFontMetricsSource, cacheKey, sourceReference);
    }

    private static function _joinCharacters(characters:Array<String>):String {
        if (characters == null || characters.length == 0) {
            return "";
        }

        var result = new StringBuf();
        for (entry in characters) {
            if (entry == null || entry.length == 0) {
                continue;
            }

            result.add(entry);
        }
        return result.toString();
    }

    private static function _charCodesToString(charCodes:Array<Int>):String {
        if (charCodes == null || charCodes.length == 0) {
            return "";
        }

        var result = new StringBuf();
        for (charCode in charCodes) {
            if (charCode < 0) {
                continue;
            }

            result.addChar(charCode);
        }
        return result.toString();
    }

    private function setupSynthetic(fontType:String, sourceKind:String, fontName:String, fontStyle:String, usesCompiledFontMetricsSource:Bool, cacheKey:String,
            sourceReference:String):Void{
        this.fontType = fontType == null ? FONT_TYPE_EMBEDDED : fontType;
        this.fontName = fontName;
        this.fontStyle = fontStyle == null ? inferFontStyle(fontName) : fontStyle;
        this._sourceKind = sourceKind == null ? "runtime" : sourceKind;
        this._sourceReference = sourceReference;
        this._usesCompiledFontMetricsSource = usesCompiledFontMetricsSource == true;
        this._cacheKey = cacheKey != null && cacheKey.length > 0 ? cacheKey : buildSyntheticFontCacheKey(this.fontName, this.fontStyle, this._sourceKind);
        _fontAtlas = new FontAtlas(this);
		_harfbuzzFont = null;
		_harfbuzzFontSize = -1;
        _embeddedMsdfData = null;
        _embeddedMsdfLookupAttempted = false;
    }

	private function ensureHarfbuzzFontSize(size:Int, ?shapingSettings:TextShapingSettings):HBFTFont {
		#if (js && html5)
		// HTML5 stays on the browser/canvas shaping path. Graphaxe should not try
		// to create or resize a HarfBuzz font on this target.
		return null;
		#end

		var resolvedShapingSettings:TextShapingSettings = TextShapingSettings.resolve(shapingSettings);
		// HTML5 device-family fallbacks such as `_sans` can resolve to a synthetic
		// Graphaxe font wrapper with no backing Lime font instance. In that case the
		// canvas-based HTML5 shaper has already provided advances/kerning, so there
		// is no HarfBuzz font to resize here.
		if (_font == null) {
			_harfbuzzFont = null;
			_harfbuzzFontSize = -1;
			return null;
		}

		if (_harfbuzzFont == null || _harfbuzzFontSize != size) {
			@:privateAccess _font.__setSize(size, Font.TEXT_DPI);
			_harfbuzzFont = new HBFTFont(_font);
			_harfbuzzFontSize = size;
		} else {
			@:privateAccess _font.__setSize(size, Font.TEXT_DPI);
		}

		_harfbuzzFont.loadFlags = resolvedShapingSettings.resolveHarfbuzzLoadFlags();
		_harfbuzzFont.changed();
		return _harfbuzzFont;
	}

    /** Each variable style owns its own native face, shaping cache and glyph atlas. */
    private static function resolveVariableStyle(base:Font, bold:Bool, italic:Bool):Font {
        if (base == null || base._font == null || (!bold && !italic)) return base;
        var needsBold = bold && base.fontStyle != FONT_STYLE_BOLD && base.fontStyle != FONT_STYLE_BOLD_ITALIC;
        var needsItalic = italic && base.fontStyle != FONT_STYLE_ITALIC && base.fontStyle != FONT_STYLE_BOLD_ITALIC;
        if (!needsBold && !needsItalic) return base;
        #if (lime_cffi && !macro)
        var clone:LimeFont = null;
        try {
            if (base._sourceBytes != null) clone = LimeFont.fromBytes(base._sourceBytes);
            else if (base._sourceKind == "assetId") clone = LimeFont.fromBytes(Assets.getBytes(base._sourceReference));
            #if sys
            else {
                var path = @:privateAccess base._font.__fontPath;
                if (path != null && FileSystem.exists(path)) clone = LimeFont.fromFile(path);
            }
            #end
            if (clone == null) return base;
            var applied = false;
            if (needsBold) applied = clone.setVariation("wght", 700) || applied;
            if (needsItalic) {
                var italicApplied = clone.setVariation("ital", 1);
                if (!italicApplied) italicApplied = clone.setVariation("slnt", -12);
                applied = italicApplied || applied;
            }
            if (!applied) return base;
            var variant = fromLimeFont(clone, base.fontType, "variableStyle", false,
                base._cacheKey + "|variable:b" + (bold ? "1" : "0") + "i" + (italic ? "1" : "0"), base._sourceReference);
            variant._sourceBytes = base._sourceBytes;
            // A baked atlas for the source's default outlines cannot serve a changed axis.
            variant._embeddedMsdfLookupAttempted = true;
            return variant;
        } catch (_:Dynamic) return base;
        #else
        return base;
        #end
    }

    /** A glyph's atlas tile; with `strokeRadius` > 0, its outline tile, grown by that many pixels. */
    private function getGlyphTileInfo(glyph:Glyph, size:Int, pixelRatio:Float = 1.0, xPhaseBucket:Int = 0, xPhaseBucketCount:Int = 1,
            ?shapingSettings:TextShapingSettings, strokeRadius:Int = 0):GlyphRenderInfo{
        return _fontAtlas.cacheGlyph(glyph, size, pixelRatio, xPhaseBucket, xPhaseBucketCount, shapingSettings, strokeRadius);
    }

    private function getEmbeddedMsdfGlyphTileInfo(glyph:Glyph, size:Int):GlyphRenderInfo{
        var msdfData = _getEmbeddedMsdfData();
        if (msdfData == null) {
            return null;
        }

        return msdfData.getGlyphRenderInfo(cast glyph, size);
    }

    private function resetGlyphAtlas():Void {
        if (_fontAtlas != null) {
            _fontAtlas.reset();
        }
    }

    private inline function canUseEmbeddedMsdf():Bool {
        return _getEmbeddedMsdfData() != null;
    }

	public inline function hasEmbeddedMsdfData():Bool {
		return _getEmbeddedMsdfData() != null;
	}

    private function _getEmbeddedMsdfData():EmbeddedMsdfFontData {
        if (_embeddedMsdfLookupAttempted) {
            return _embeddedMsdfData;
        }

        _embeddedMsdfLookupAttempted = true;
        if (fontType != FONT_TYPE_EMBEDDED || _sourceReference == null || _sourceReference.length == 0) {
            return null;
        }

        _embeddedMsdfData = EmbeddedMsdfFontData.resolve(_sourceReference);
        return _embeddedMsdfData;
    }

    private static function ensureRegisteredFonts():Void {
        if (_registeredFontsByName == null) {
            _registeredFontsByName = [];
            _registeredFontsByAssetId = [];
            _assetFontsStale = true;
            // A library registered or loaded later (lime's preloader, a library loaded at runtime) brings fonts the
            // first scan could not see: rescan then, and forget lookups that missed or fell back meanwhile.
            Assets.onChange.add(_onAssetLibrariesChanged);
        }
        if (!_assetFontsStale) {
            return;
        }
        _assetFontsStale = false;

        var assetIds:Array<String> = Assets.list(AssetType.FONT);
        if (assetIds == null) {
            return;
        }

        for (assetId in assetIds) {
            if (_registeredFontsByAssetId.exists(assetId)) {
                continue;
            }

            var assetFont:Font = _loadAssetFont(assetId);
            if (assetFont == null) {
                continue;
            }

            var canonicalFont:Font = _registerNamedFont(_registeredFontsByName, assetFont);
            _registeredFontsByAssetId.set(assetId, canonicalFont);
        }
    }

    private static var _assetFontsStale:Bool = false;

    private static function _onAssetLibrariesChanged():Void {
        _assetFontsStale = true;
        EmbeddedMsdfFontData.forgetMissing();
        _clearResolvedFontRequestCache();
    }

    /** Learns the system's fonts' names from their files, loading none of them. */
    private static function ensureSystemFonts():Void {
        if (_systemFacesByName != null) {
            return;
        }

        _systemFacesByName = [];
        ensureRegisteredFonts();

        #if sys
        for (directory in buildSystemFontSearchDirectories()) {
            if (directory == null || directory.length == 0 || !FileSystem.exists(directory) || !FileSystem.isDirectory(directory)) {
                continue;
            }

            scanSystemFontDirectory(directory);
        }
        #end
    }

    private static function _loadAssetFont(assetId:String):Font {
        if (assetId == null || assetId.length == 0 || !Assets.exists(assetId, AssetType.FONT)) {
            return null;
        }

        try {
            var limeFont:LimeFont = cast Assets.getFont(assetId);
            if (limeFont == null) {
                return null;
            }

            return fromLimeFont(limeFont, FONT_TYPE_EMBEDDED, "registeredAsset", true,
                buildResolvedFontCacheKey(limeFont, assetId, "registeredAsset"), assetId);
        } catch (error:Dynamic) {
            return null;
        }
    }

    private static function _coerceRegisteredFont(font:Dynamic):Font {
        if (font == null) {
            return null;
        }

        if (Std.isOfType(font, Font)) {
            return cast font;
        }

        var candidate:Dynamic = font;
        if (!Std.isOfType(candidate, LimeFont)) {
            try {
                candidate = Type.createInstance(cast font, []);
            } catch (error:Dynamic) {
                return null;
            }
        }

        if (Std.isOfType(candidate, Font)) {
            return cast candidate;
        }

        if (Std.isOfType(candidate, LimeFont)) {
            var limeFont:LimeFont = cast candidate;
            return fromLimeFont(limeFont, FONT_TYPE_EMBEDDED, "registeredClass", true,
                buildResolvedFontCacheKey(limeFont, getResolvedFontName(limeFont), "registeredClass"), null);
        }

        return null;
    }

    private static function _appendUniqueEnumeratedFont(result:Array<Font>, seenCacheKeys:Map<String, Bool>, font:Font):Void {
        if (font == null) {
            return;
        }

        var cacheKey:String = font._cacheKey;
        if (cacheKey == null || cacheKey.length == 0) {
            cacheKey = font.fontType + "|" + font.fontName;
        }

        if (seenCacheKeys.exists(cacheKey)) {
            return;
        }

        seenCacheKeys.set(cacheKey, true);
        result.push(font);
    }

    private static function _registerNamedFont(fontsByName:Map<String, Font>, font:Font):Font {
        if (font == null || font.fontName == null || font.fontName.length == 0) {
            return font;
        }

        _registerNamed(fontsByName, font, font.fontName, font.fontStyle, registered -> registered.fontStyle);
        var fontKey:String = normalizeFontLookupKey(font.fontName);
        return fontKey.length == 0 || !fontsByName.exists(fontKey) ? font : fontsByName.get(fontKey);
    }

    /** Files `entry`, a font or a system face, under its name, its family's and its style's. */
    private static function _registerNamed<T>(byName:Map<String, T>, entry:T, fontName:String, fontStyle:String, styleOf:T->String):Void {
        var baseName:String = getFontNameBase(fontName);
        if (baseName.length == 0) {
            baseName = fontName;
        }

        _registerFontAlias(byName, fontName, entry, true);
        _registerPreferredFamilyAlias(byName, baseName, entry, fontStyle, styleOf);
        for (styleAlias in buildRegisteredFontStyleAliases(baseName, fontStyle)) {
            _registerFontAlias(byName, styleAlias, entry, true);
        }
    }

    private static inline function isAbsoluteFontPath(value:String):Bool {
        if (value == null || value.length == 0) {
            return false;
        }

        if (~/^[A-Za-z]:[\\\/]/.match(value)) {
            return true;
        }

        var firstChar:String = value.charAt(0);
        return firstChar == "/" || firstChar == "\\";
    }

    public static function isExplicitFontSource(value:String):Bool {
        if (value == null) return false;
        var source:String = StringTools.trim(value).toLowerCase();
        return StringTools.endsWith(source, ".ttf")
            || StringTools.endsWith(source, ".otf")
            || StringTools.endsWith(source, ".ttc")
            || StringTools.endsWith(source, ".woff")
            || StringTools.endsWith(source, ".woff2");
    }

    private static inline function normalizeFontLookupKey(value:String):String {
        return value == null ? "" : StringTools.trim(value).toLowerCase();
    }

    private static inline function _buildResolvedFontRequestCacheKey(source:String, bold:Bool, italic:Bool):String {
        var resolvedSource:String = source == null ? "" : StringTools.trim(source);
        return resolvedSource + "|b" + (bold ? "1" : "0") + "|i" + (italic ? "1" : "0");
    }

    private static function _getResolvedFontRequestCache():Map<String, Font> {
        if (_resolvedFontRequests == null) {
            _resolvedFontRequests = [];
        }

        return _resolvedFontRequests;
    }

    private static inline function _rememberResolvedFontRequest(cacheKey:String, font:Font):Font {
        if (font != null) {
            _getResolvedFontRequestCache().set(cacheKey, font);
        }

        return font;
    }

    private static function _clearResolvedFontRequestCache():Void {
        _resolvedFontRequests = [];
        RichTextFormat.__invalidateResolvedStateCache();
    }

    private static function _resetGlyphAtlasesInMap(fontMap:Map<String, Font>, seenFonts:Map<String, Bool>):Void {
        if (fontMap == null) {
            return;
        }

        for (font in fontMap) {
            _resetGlyphAtlas(font, seenFonts);
        }
    }

    private static function _resetGlyphAtlas(font:Font, seenFonts:Map<String, Bool>):Void {
        if (font == null) {
            return;
        }

        var cacheKey:String = font._cacheKey != null && font._cacheKey.length > 0
            ? font._cacheKey
            : font.fontType + "|" + font.fontName + "|" + font.fontStyle;
        if (seenFonts.exists(cacheKey)) {
            return;
        }

        seenFonts.set(cacheKey, true);
        font.resetGlyphAtlas();
    }

    private static function appendUniqueFontVariant(target:Array<String>, value:String):Void {
        var trimmedValue:String = value == null ? "" : StringTools.trim(value);
        if (trimmedValue.length == 0) {
            return;
        }

        for (existingValue in target) {
            if (normalizeFontLookupKey(existingValue) == normalizeFontLookupKey(trimmedValue)) {
                return;
            }
        }

        target.push(trimmedValue);
    }

    private static function getFontNameBase(value:String):String {
        var trimmedValue:String = value == null ? "" : StringTools.trim(value);
        var lowerValue:String = trimmedValue.toLowerCase();
        if (StringTools.endsWith(lowerValue, " bold italic")) {
            return StringTools.trim(trimmedValue.substr(0, trimmedValue.length - " bold italic".length));
        }

        if (StringTools.endsWith(lowerValue, " italic bold")) {
            return StringTools.trim(trimmedValue.substr(0, trimmedValue.length - " italic bold".length));
        }

        if (StringTools.endsWith(lowerValue, " bold oblique")) {
            return StringTools.trim(trimmedValue.substr(0, trimmedValue.length - " bold oblique".length));
        }

        if (StringTools.endsWith(lowerValue, " oblique bold")) {
            return StringTools.trim(trimmedValue.substr(0, trimmedValue.length - " oblique bold".length));
        }

        if (StringTools.endsWith(lowerValue, " italic")) {
            return StringTools.trim(trimmedValue.substr(0, trimmedValue.length - " italic".length));
        }

        if (StringTools.endsWith(lowerValue, " oblique")) {
            return StringTools.trim(trimmedValue.substr(0, trimmedValue.length - " oblique".length));
        }

        if (StringTools.endsWith(lowerValue, " bold")) {
            return StringTools.trim(trimmedValue.substr(0, trimmedValue.length - " bold".length));
        }

        if (StringTools.endsWith(lowerValue, " regular")) {
            return StringTools.trim(trimmedValue.substr(0, trimmedValue.length - " regular".length));
        }

        if (StringTools.endsWith(lowerValue, " normal")) {
            return StringTools.trim(trimmedValue.substr(0, trimmedValue.length - " normal".length));
        }

        return trimmedValue;
    }

    private static function buildRegisteredFontStyleAliases(baseName:String, fontStyle:String):Array<String> {
        var aliases:Array<String> = [];
        var resolvedBaseName:String = getFontNameBase(baseName);
        if (resolvedBaseName.length == 0) {
            return aliases;
        }

        switch (fontStyle) {
            case FONT_STYLE_BOLD:
                appendUniqueFontVariant(aliases, resolvedBaseName + " Bold");
            case FONT_STYLE_ITALIC:
                appendUniqueFontVariant(aliases, resolvedBaseName + " Italic");
                appendUniqueFontVariant(aliases, resolvedBaseName + " Oblique");
            case FONT_STYLE_BOLD_ITALIC:
                appendUniqueFontVariant(aliases, resolvedBaseName + " Bold Italic");
                appendUniqueFontVariant(aliases, resolvedBaseName + " Italic Bold");
                appendUniqueFontVariant(aliases, resolvedBaseName + " Bold Oblique");
                appendUniqueFontVariant(aliases, resolvedBaseName + " Oblique Bold");
            default:
                appendUniqueFontVariant(aliases, resolvedBaseName + " Regular");
                appendUniqueFontVariant(aliases, resolvedBaseName + " Normal");
        }

        return aliases;
    }

    private static function _registerFontAlias<T>(byName:Map<String, T>, alias:String, entry:T, replaceExisting:Bool):Void {
        var aliasKey:String = normalizeFontLookupKey(alias);
        if (aliasKey.length == 0) {
            return;
        }

        if (replaceExisting || !byName.exists(aliasKey)) {
            byName.set(aliasKey, entry);
        }
    }

    /** The family's name goes to its first face, or to its first regular one once there is one. */
    private static function _registerPreferredFamilyAlias<T>(byName:Map<String, T>, familyName:String, entry:T, entryStyle:String, styleOf:T->String):Void {
        var familyKey:String = normalizeFontLookupKey(familyName);
        if (familyKey.length == 0) {
            return;
        }

        if (!byName.exists(familyKey)) {
            byName.set(familyKey, entry);
            return;
        }

        var existing:T = byName.get(familyKey);
        if (existing == null || (_isRegularFontStyle(entryStyle) && !_isRegularFontStyle(styleOf(existing)))) {
            byName.set(familyKey, entry);
        }
    }

    private static inline function _isRegularFontStyle(fontStyle:String):Bool {
        return fontStyle == null || fontStyle == FONT_STYLE_REGULAR;
    }

    private static function buildFontNameVariants(source:String, bold:Bool, italic:Bool):Array<String> {
        var variants:Array<String> = [];
        var trimmedSource:String = source == null ? "" : StringTools.trim(source);
        if (trimmedSource.length == 0) {
            return variants;
        }

        var baseName:String = getFontNameBase(trimmedSource);
        if (bold && italic) {
            appendUniqueFontVariant(variants, baseName + " Bold Italic");
        }

        if (bold) {
            appendUniqueFontVariant(variants, baseName + " Bold");
        }

        if (italic) {
            appendUniqueFontVariant(variants, baseName + " Italic");
        }

        appendUniqueFontVariant(variants, trimmedSource);
        appendUniqueFontVariant(variants, baseName);

        if (!bold && !italic) {
            appendUniqueFontVariant(variants, baseName + " Regular");
            appendUniqueFontVariant(variants, baseName + " Normal");
        }

        return variants;
    }

    private static function resolveNamedFontVariant(source:String, bold:Bool, italic:Bool, fontsByName:Map<String, Font>):Font {
        for (variant in buildFontNameVariants(source, bold, italic)) {
            var key:String = normalizeFontLookupKey(variant);
            if (key.length > 0 && fontsByName.exists(key)) {
                return fontsByName.get(key);
            }
        }

        return null;
    }

    private static function resolveRegisteredFont(source:String, bold:Bool, italic:Bool):Font {
        ensureRegisteredFonts();
        return resolveNamedFontVariant(source, bold, italic, _registeredFontsByName);
    }

    /** The first of the request's names that a system font answers to, loading that one alone; one that won't load is passed over. */
    private static function resolveSystemFont(source:String, bold:Bool, italic:Bool):Font {
        ensureSystemFonts();
        for (variant in buildFontNameVariants(source, bold, italic)) {
            var key:String = normalizeFontLookupKey(variant);
            var font:Font = key.length > 0 ? _loadSystemFace(_systemFacesByName.get(key)) : null;
            if (font != null) {
                return font;
            }
        }

        return null;
    }

    /** `face` loaded, once; null if it won't load. */
    private static function _loadSystemFace(face:SystemFontFace):Font {
        if (face == null) {
            return null;
        }

        if (face.font == null && !face.unloadable) {
            face.font = _loadSystemFontFile(face.path);
            face.unloadable = face.font == null;
        }

        return face.font;
    }

    /** Loads a system font file, with all of it in memory on Windows; tests stand in for it. */
    private static var _loadSystemFontFile:String->Font = _loadSystemFontFileFromDisk;

    private static function _loadSystemFontFileFromDisk(path:String):Font {
        #if sys
        var loadedFont:LimeFont = null;
        try {
            loadedFont = LimeFont.fromFile(path);
        } catch (error:Dynamic) {}

        if (loadedFont != null) {
            return fromLimeFont(loadedFont, FONT_TYPE_DEVICE, "systemFile", false, buildResolvedFontCacheKey(loadedFont, path, "systemFile"), path);
        }
        #end
        return null;
    }

    /**
        A registered regular font, else a system one, else any font: the first `enumerateFonts(true)` lists of each, but
        loading only the system font it takes.
    **/
    private static function resolveAnyAvailableFont():Font {
        ensureRegisteredFonts();
        var firstFont:Font = null;
        for (font in _registeredFontsByName) {
            if (font == null) {
                continue;
            }

            if (firstFont == null) {
                firstFont = font;
            }

            if (_isRegularFontStyle(font.fontStyle)) {
                return font;
            }
        }

        ensureSystemFonts();
        for (face in _systemFacesByName) {
            if (_isRegularFontStyle(face.fontStyle) && _loadSystemFace(face) != null) {
                return face.font;
            }
        }

        if (firstFont != null) {
            return firstFont;
        }

        for (face in _systemFacesByName) {
            if (_loadSystemFace(face) != null) {
                return face.font;
            }
        }

        return null;
    }

    private static function resolveFileFont(source:String):Font {
        if (source == null || source.length == 0) {
            return null;
        }

        #if sys
        if (isAbsoluteFontPath(source) || FileSystem.exists(source)) {
            try {
                if (FileSystem.exists(source) && !FileSystem.isDirectory(source)) {
                    var fileFont:LimeFont = LimeFont.fromFile(source);
                    if (fileFont != null) {
                        return fromLimeFont(fileFont, FONT_TYPE_DEVICE, "filePath", false, buildResolvedFontCacheKey(fileFont, source, "filePath"), source);
                    }
                }
            } catch (error:Dynamic) {}
        }
        #end

        return null;
    }

    private static function getGenericAliasFamilies(alias:String):Array<String> {
        return switch (normalizeFontLookupKey(alias)) {
            #if windows
            case "_sans": ["Segoe UI", "Arial", "Helvetica"];
            case "_serif": ["Cambria", "Georgia", "Times New Roman", "Constantia", "Sitka Text", "Times", "Noto Serif", "DejaVu Serif", "Liberation Serif"];
            case "_typewriter": ["Courier New", "Courier"];
            #elseif (mac || ios || tvos)
            case "_sans": ["Arial", "Helvetica"];
            case "_serif": ["Georgia", "Times New Roman", "Times"];
            case "_typewriter": ["Courier New", "Courier"];
            #elseif linux
            case "_sans": ["Noto Sans", "DejaVu Sans", "Liberation Sans", "Arial"];
            case "_serif": ["Noto Serif", "DejaVu Serif", "Liberation Serif", "Times New Roman", "Times"];
            case "_typewriter": ["Noto Mono", "DejaVu Sans Mono", "Liberation Mono", "Courier New", "Courier"];
            #elseif android
            case "_sans": ["Roboto", "Noto Sans", "Droid Sans"];
            case "_serif": ["Noto Serif", "Droid Serif"];
            case "_typewriter": ["Roboto Mono", "Noto Mono", "Droid Sans Mono"];
            #else
            case "_sans": ["Noto Sans", "Arial", "Helvetica", "DejaVu Sans"];
            case "_serif": ["Noto Serif", "Georgia", "Times New Roman", "Times", "DejaVu Serif"];
            case "_typewriter": ["Noto Mono", "Courier New", "Courier", "DejaVu Sans Mono"];
            #end
            default: null;
        }
    }

	private static function resolveGenericAlias(source:String, bold:Bool, italic:Bool):Font {
		var candidates:Array<String> = getGenericAliasFamilies(source);
		if (candidates == null) {
			return null;
		}

		#if sys
		var fallbackFont:Font = resolveGenericAliasFileFallback(source, bold, italic);
		if (fallbackFont != null) {
			return fallbackFont;
		}
		#end

		for (candidate in candidates) {
			var font:Font = resolveSystemFont(candidate, bold, italic);
			if (font != null) {
				return font;
			}
		}

		return null;
	}

    @:dox(hide)
    public static function getResolvedFontName(font:LimeFont):String {
        if (font == null) {
            return null;
        }

        var fontName:Dynamic = Reflect.field(font, "fontName");
        if (fontName != null && Std.string(fontName).length > 0) {
            return Std.string(fontName);
        }

        var name:Dynamic = Reflect.field(font, "name");
        if (name != null && Std.string(name).length > 0) {
            return Std.string(name);
        }

        var familyName:Dynamic = Reflect.field(font, "family_name");
        if (familyName != null && Std.string(familyName).length > 0) {
            return Std.string(familyName);
        }

        return null;
    }

    @:dox(hide)
    public static function getResolvedFontStyle(font:LimeFont, fallbackFontName:String):String {
        if (font != null) {
            // Native family names often omit the face style; use FreeType's flags first.
            var nativeBold = Reflect.field(font, "isBold") == true, nativeItalic = Reflect.field(font, "isItalic") == true;
            if (nativeBold || nativeItalic) return resolveNativeFontStyle(nativeBold, nativeItalic, fallbackFontName);
            var styleName:Dynamic = Reflect.field(font, "style_name");
            if (styleName == null) {
                styleName = Reflect.field(font, "styleName");
            }
            if (styleName != null) {
                var resolvedStyleName:String = StringTools.trim(Std.string(styleName));
                if (resolvedStyleName.length > 0) {
                    return inferFontStyle(resolvedStyleName);
                }
            }
        }

        return inferFontStyle(fallbackFontName);
    }

    /** A Lime font's style from FreeType's flags, which a native font always has, else from its name, as `getResolvedFontStyle` takes it. */
    private static function resolveNativeFontStyle(bold:Bool, italic:Bool, fontName:String):String {
        if (bold || italic) {
            return bold ? (italic ? FONT_STYLE_BOLD_ITALIC : FONT_STYLE_BOLD) : FONT_STYLE_ITALIC;
        }

        return inferFontStyle(fontName);
    }

    private static function inferFontStyle(fontName:String):String {
        var normalized:String = normalizeFontLookupKey(fontName);
        if (normalized.indexOf("bold italic") != -1 || normalized.indexOf("italic bold") != -1) {
            return FONT_STYLE_BOLD_ITALIC;
        }

        var hasBold:Bool = normalized.indexOf("bold") != -1;
        var hasItalic:Bool = normalized.indexOf("italic") != -1 || normalized.indexOf("oblique") != -1;
        if (hasBold && hasItalic) {
            return FONT_STYLE_BOLD_ITALIC;
        }

        if (hasBold) {
            return FONT_STYLE_BOLD;
        }

        if (hasItalic) {
            return FONT_STYLE_ITALIC;
        }

        return FONT_STYLE_REGULAR;
    }

    private static function buildResolvedFontCacheKey(font:LimeFont, source:String, sourceKind:String):String {
        var resolvedFontName:String = getResolvedFontName(font);
        var resolvedFontStyle:String = getResolvedFontStyle(font, resolvedFontName);
        if (resolvedFontName != null && resolvedFontName.length > 0) {
            return buildSyntheticFontCacheKey(resolvedFontName, resolvedFontStyle, sourceKind);
        }

        var resolvedSource:String = source == null ? "" : StringTools.trim(source);
        if (resolvedSource.length > 0) {
            return buildSyntheticFontCacheKey(resolvedSource, resolvedFontStyle, sourceKind);
        }

        return buildSyntheticFontCacheKey("", resolvedFontStyle, sourceKind);
    }

    private static inline function buildSyntheticFontCacheKey(fontName:String, fontStyle:String, sourceKind:String):String {
        var resolvedSourceKind:String = sourceKind == null ? "runtime" : sourceKind;
        var resolvedFontName:String = fontName == null ? "" : StringTools.trim(fontName);
        var resolvedFontStyle:String = fontStyle == null ? FONT_STYLE_REGULAR : fontStyle;
        return resolvedSourceKind + "|" + resolvedFontName + "|" + resolvedFontStyle;
    }

    private static inline function resolveRequestedFontStyle(bold:Bool, italic:Bool):String {
        if (bold && italic) {
            return FONT_STYLE_BOLD_ITALIC;
        }

        if (bold) {
            return FONT_STYLE_BOLD;
        }

        if (italic) {
            return FONT_STYLE_ITALIC;
        }

        return FONT_STYLE_REGULAR;
    }

    #if (js && html5)
    private static function resolveHtml5DeviceFont(source:String, bold:Bool, italic:Bool):Font {
        var trimmedSource:String = source == null ? "" : StringTools.trim(source);
        if (trimmedSource.length == 0 || _looksLikeFontResourceIdentifier(trimmedSource)) {
            return null;
        }

        return fromHtml5DeviceFont(trimmedSource, resolveRequestedFontStyle(bold, italic), "html5DeviceFamily",
            buildSyntheticFontCacheKey(trimmedSource, resolveRequestedFontStyle(bold, italic), "html5DeviceFamily"));
    }
    #end

    private static inline function _looksLikeFontResourceIdentifier(source:String):Bool {
        var normalizedSource:String = source == null ? "" : StringTools.trim(source).toLowerCase();
        return normalizedSource.indexOf("/") != -1
            || normalizedSource.indexOf("\\") != -1
            || StringTools.endsWith(normalizedSource, ".ttf")
            || StringTools.endsWith(normalizedSource, ".otf")
            || StringTools.endsWith(normalizedSource, ".ttc")
            || StringTools.endsWith(normalizedSource, ".otc");
    }

    #if sys
    private static function getSystemFontsDirectory():String {
        var fontsDirectory:String = System.fontsDirectory;
        if (fontsDirectory != null && StringTools.trim(fontsDirectory).length > 0) {
            return fontsDirectory;
        }

        #if windows
        return "C:\\WINDOWS\\Fonts";
        #else
        return null;
        #end
    }

    private static function appendUniqueDirectory(target:Array<String>, directory:String):Void {
        if (directory == null || directory.length == 0) {
            return;
        }

        for (existing in target) {
            if (normalizeDirectory(existing) == normalizeDirectory(directory)) {
                return;
            }
        }

        target.push(directory);
    }

    /** One spelling of a folder, where the system's own and Graphaxe's might differ, as `C:\Windows\Fonts` and `C:\WINDOWS\Fonts` do. */
    private static function normalizeDirectory(directory:String):String {
        var normalized:String = StringTools.replace(directory, "\\", "/");
        while (normalized.length > 1 && StringTools.endsWith(normalized, "/")) {
            normalized = normalized.substr(0, normalized.length - 1);
        }

        #if windows
        normalized = normalized.toLowerCase();
        #end
        return normalized;
    }

    private static function buildSystemFontSearchDirectories():Array<String> {
        var directories:Array<String> = [];
        appendUniqueDirectory(directories, getSystemFontsDirectory());

        #if windows
        appendUniqueDirectory(directories, "C:\\WINDOWS\\Fonts");
        #elseif (mac || ios || tvos)
        appendUniqueDirectory(directories, "/System/Library/Fonts");
        appendUniqueDirectory(directories, "/Library/Fonts");
        var homeDirectory:String = Sys.getEnv("HOME");
        if (homeDirectory != null && homeDirectory.length > 0) {
            appendUniqueDirectory(directories, homeDirectory + "/Library/Fonts");
        }
        #elseif linux
        appendUniqueDirectory(directories, "/usr/share/fonts");
        appendUniqueDirectory(directories, "/usr/local/share/fonts");
        var homeDirectory:String = Sys.getEnv("HOME");
        if (homeDirectory != null && homeDirectory.length > 0) {
            appendUniqueDirectory(directories, homeDirectory + "/.fonts");
            appendUniqueDirectory(directories, homeDirectory + "/.local/share/fonts");
        }
        #end

        return directories;
    }

    private static function isFontFile(path:String):Bool {
        var lowerPath:String = path == null ? "" : path.toLowerCase();
        return StringTools.endsWith(lowerPath, ".ttf")
            || StringTools.endsWith(lowerPath, ".otf")
            || StringTools.endsWith(lowerPath, ".ttc")
            || StringTools.endsWith(lowerPath, ".otc");
    }

    private static function scanSystemFontDirectory(directory:String):Void {
        var entries:Array<String>;
        try {
            entries = FileSystem.readDirectory(directory);
        } catch (error:Dynamic) {
            return;
        }

        for (entry in entries) {
            var path:String = directory;
            if (!StringTools.endsWith(path, "/") && !StringTools.endsWith(path, "\\")) {
                path += "/";
            }
            path += entry;

            if (FileSystem.isDirectory(path)) {
                scanSystemFontDirectory(path);
                continue;
            }

            if (!isFontFile(path)) {
                continue;
            }

            // Known by the name and style the file says it has, as it would be once loaded
            var names:FontFileNames = FontFileNames.readFile(path);
            if (names == null || names.name == null || names.name.length == 0) {
                continue;
            }

            var face = new SystemFontFace(path, names.name, resolveNativeFontStyle(names.bold, names.italic, names.name));
            _registerNamed(_systemFacesByName, face, face.fontName, face.fontStyle, registered -> registered.fontStyle);
        }
    }

    private static function buildSystemFontPath(fontsDirectory:String, fileName:String):String {
        if (fontsDirectory == null || fontsDirectory.length == 0 || fileName == null || fileName.length == 0) {
            return null;
        }

        var needsSeparator:Bool = !StringTools.endsWith(fontsDirectory, "\\") && !StringTools.endsWith(fontsDirectory, "/");
        return needsSeparator ? fontsDirectory + "/" + fileName : fontsDirectory + fileName;
    }

    private static function loadFirstExistingFont(paths:Array<String>, fontType:String, sourceKind:String):Font {
        if (paths == null) {
            return null;
        }

        for (path in paths) {
            if (path == null || path.length == 0 || !FileSystem.exists(path)) {
                continue;
            }

            var font:LimeFont = LimeFont.fromFile(path);
            if (font != null) {
                return fromLimeFont(font, fontType, sourceKind, false, buildResolvedFontCacheKey(font, path, sourceKind), path);
            }
        }

        return null;
    }

    private static function resolveGenericAliasFileFallback(source:String, bold:Bool, italic:Bool):Font {
        var aliasKey:String = normalizeFontLookupKey(source);
        var fontsDirectory:String = getSystemFontsDirectory();
        if (fontsDirectory == null || fontsDirectory.length == 0) {
            return null;
        }

        var fileNames:Array<String> = null;
        #if windows
        fileNames = switch (aliasKey) {
            case "_sans":
                bold && italic ? ["arialbi.ttf"] : bold ? ["arialbd.ttf"] : italic ? ["ariali.ttf"] : ["arial.ttf"];
            case "_serif":
                bold && italic ? ["timesbi.ttf"] : bold ? ["timesbd.ttf"] : italic ? ["timesi.ttf"] : ["times.ttf"];
            case "_typewriter":
                bold && italic ? ["courbi.ttf"] : bold ? ["courbd.ttf"] : italic ? ["couri.ttf"] : ["cour.ttf"];
            default:
                null;
        }
        #end

        if (fileNames == null) {
            return null;
        }

        var paths:Array<String> = [];
        for (fileName in fileNames) {
            var path:String = buildSystemFontPath(fontsDirectory, fileName);
            if (path != null) {
                paths.push(path);
            }
        }

        return loadFirstExistingFont(paths, FONT_TYPE_DEVICE, "genericAliasFile");
    }
    #end
}
