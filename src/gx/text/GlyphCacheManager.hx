package gx.text;

import StringTools;
import haxe.crypto.Md5;
import haxe.ds.IntMap;
import haxe.ds.ObjectMap;
import haxe.ds.StringMap;
import lime.text.Glyph;
import gx.text.AntiAliasType;
import gx.text.engine.TextShapingSettings;
#if (js && html5)
import gx.text._internal.html5.Html5GlyphRasterizer;
#end
import gx.text.FontAtlas.AtlasCollection;
import gx.text.FontAtlas.AtlasObject;
#if (js && html5)
import js.Browser;
import js.html.DivElement;
import js.html.Element;
#end

@:access(gx.text.Font)
@:access(gx.text.RichTextFormat)
@:dox(hide)
final class GlyphCacheManager {
	private static inline var DEFAULT_MAX_RESIDENT_ATLAS_BYTES:Int = 64 * 1024 * 1024;
	public static inline var COMMON_UI_CHARACTERS:String =
		"ABCDEFGHIJKLMNOPQRSTUVWXYZ"
		+ "abcdefghijklmnopqrstuvwxyz"
		+ "0123456789"
		+ " !?.,:;+-=*/_()[]{}<>@#%^&$~`'\"\\|";
	public static inline var COMMON_LATIN_ACCENT_CHARACTERS:String =
		"ÀÁÂÃÄÅÆÇÈÉÊËÌÍÎÏÑÒÓÔÕÖØÙÚÛÜÝ"
		+ "àáâãäåæçèéêëìíîïñòóôõöøùúûüýÿ"
		+ "ŒœŠšŽžŸ‘’“”„–—…•€";
	#if (js && html5)
	private static inline var INSPECTOR_CONTAINER_ID:String = "text-renderer-atlas-inspector";
	#end

	private static var _atlasCaptureDepth:Int = 0;
	private static var _capturedAtlases:ObjectMap<AtlasObject, Bool>;
	private static var _cacheBatchDepth:Int = 0;
	private static var _maxResidentAtlasBytes:Int = DEFAULT_MAX_RESIDENT_ATLAS_BYTES;
	private static var _pendingBatchCollections:Array<AtlasCollection> = [];
	private static var _pinnedAtlasRequests:StringMap<Array<AtlasObject>> = new StringMap();
	private static var _residentAtlasBytes:Int = 0;
	private static var _residentAtlasTouchTick:Int = 0;
	private static var _residentAtlases:Array<AtlasObject> = [];
	public static var atlasInspectorEnabled(get, set):Bool;
	public static var maxResidentAtlasBytes(get, set):Int;
	public static var residentAtlasBytes(get, never):Int;
	public static var residentAtlasPageCount(get, never):Int;
	#if (js && html5)
	private static var _atlasInspectorEnabled:Bool = false;
	private static var _inspectorRegisteredAtlases:Array<FontAtlas> = [];
	private static var _inspectorDumpScheduled:Bool = false;
	private static var _inspectorHooksInstalled:Bool = false;
	#else
	private static var _atlasInspectorEnabled:Bool = false;
	#end

	public static function beginCacheBatch():Void {
		_cacheBatchDepth++;
	}

	public static function endCacheBatch():Void {
		if (_cacheBatchDepth <= 0) {
			return;
		}

		_cacheBatchDepth--;
		if (_cacheBatchDepth > 0) {
			return;
		}

		var pendingCollections:Array<AtlasCollection> = _pendingBatchCollections;
		_pendingBatchCollections = [];
		for (collection in pendingCollections) {
			if (collection != null) {
				collection.flushPendingGlyphWrites();
			}
		}

		enforceResidentAtlasBudget();
	}

	public static function isCacheBatchActive():Bool {
		return _cacheBatchDepth > 0;
	}

	public static function registerPendingBatchCollection(collection:AtlasCollection):Void {
		if (collection == null || _pendingBatchCollections.indexOf(collection) != -1) {
			return;
		}

		_pendingBatchCollections.push(collection);
	}

	public static function prewarmFormatCharacters(format:RichTextFormat, characters:String = null, ?shapingSettings:TextShapingSettings,
			pixelRatio:Float = 1.0, xPhaseBucketCount:Int = -1, pin:Bool = true, requestKey:String = null):Void {
		if (format == null) {
			return;
		}

		var resolvedFormat:RichTextFormat = format.cloneResolved();
		prewarmFontCharacters(resolvedFormat.__font, resolvedFormat.__resolvedSize, characters, shapingSettings, pixelRatio, xPhaseBucketCount, pin,
			requestKey != null ? requestKey : _buildPrewarmRequestKey(resolvedFormat.__font, resolvedFormat.__resolvedSize, characters, shapingSettings, pixelRatio,
				xPhaseBucketCount));
	}

	public static function prewarmFontCharacters(font:Font, size:Int, characters:String = null, ?shapingSettings:TextShapingSettings,
			pixelRatio:Float = 1.0, xPhaseBucketCount:Int = -1, pin:Bool = true, requestKey:String = null):Void {
		if (font == null || size <= 0) {
			if (pin && requestKey != null && requestKey.length > 0) {
				releasePinnedRequest(requestKey);
			}
			return;
		}

		var resolvedCharacters:String = characters != null ? characters : COMMON_UI_CHARACTERS;
		if (resolvedCharacters.length == 0) {
			if (pin && requestKey != null && requestKey.length > 0) {
				releasePinnedRequest(requestKey);
			}
			return;
		}

		var resolvedPhaseBucketCount:Int = _resolvePhaseBucketCount(xPhaseBucketCount, shapingSettings);
		var capturedAtlases:Array<AtlasObject> = _captureTouchedAtlases(function():Void {
			beginCacheBatch();
			try {
				_prewarmFontCharactersInternal(font, size, resolvedCharacters, shapingSettings, pixelRatio, resolvedPhaseBucketCount);
			} catch (error:Dynamic) {
				endCacheBatch();
				throw error;
			}
			endCacheBatch();
		});

		if (pin) {
			_registerPinnedRequest(requestKey != null ? requestKey : _buildPrewarmRequestKey(font, size, resolvedCharacters, shapingSettings, pixelRatio,
				resolvedPhaseBucketCount), capturedAtlases);
		}
	}

	public static function releasePinnedRequest(requestKey:String):Void {
		_releasePinnedRequest(requestKey);
	}

	public static function releasePinnedRequestsByPrefix(prefix:String):Void {
		if (prefix == null || prefix.length == 0) {
			return;
		}

		var matchingKeys:Array<String> = [];
		for (requestKey in _pinnedAtlasRequests.keys()) {
			if (requestKey != null && StringTools.startsWith(requestKey, prefix)) {
				matchingKeys.push(requestKey);
			}
		}

		for (requestKey in matchingKeys) {
			_releasePinnedRequest(requestKey);
		}
	}

	public static function get_atlasInspectorEnabled():Bool {
		return _atlasInspectorEnabled;
	}

	public static function set_atlasInspectorEnabled(value:Bool):Bool {
		_atlasInspectorEnabled = value;
		#if (js && html5)
		_installAtlasInspectorHooks();
		if (value) {
			_renderAtlasInspector();
		} else {
			_removeAtlasInspector();
		}
		#end
		return value;
	}

	public static function setAtlasInspectorEnabled(value:Bool):Void {
		atlasInspectorEnabled = value;
	}

	public static function showAtlasInspector():Void {
		atlasInspectorEnabled = true;
	}

	public static function isAtlasInspectorSupported():Bool {
		#if (js && html5)
		return true;
		#else
		return false;
		#end
	}

	public static function refreshAtlasInspector():Void {
		#if (js && html5)
		if (!_atlasInspectorEnabled) {
			return;
		}
		_renderAtlasInspector();
		#end
	}

	public static function hideAtlasInspector():Void {
		atlasInspectorEnabled = false;
	}

	public static function markAtlasInspectorDirty():Void {
		#if (js && html5)
		if (!_atlasInspectorEnabled || Browser.document == null || Browser.document.body == null) {
			return;
		}

		if (_inspectorDumpScheduled) {
			return;
		}

		_inspectorDumpScheduled = true;
		Browser.window.setTimeout(function():Void {
			_inspectorDumpScheduled = false;
			_renderAtlasInspector();
		}, 150);
		#end
	}

	public static function registerAtlas(fontAtlas:FontAtlas):Void {
		#if (js && html5)
		if (_inspectorRegisteredAtlases.indexOf(fontAtlas) == -1) {
			_inspectorRegisteredAtlases.push(fontAtlas);
		}

		_installAtlasInspectorHooks();
		#end
	}

	public static function unregisterAtlas(fontAtlas:FontAtlas):Void {
		#if (js && html5)
		_inspectorRegisteredAtlases.remove(fontAtlas);
		#end
	}

	public static function get_maxResidentAtlasBytes():Int {
		return _maxResidentAtlasBytes;
	}

	public static function set_maxResidentAtlasBytes(value:Int):Int {
		_maxResidentAtlasBytes = value;
		if (_cacheBatchDepth == 0) {
			enforceResidentAtlasBudget();
		}
		return _maxResidentAtlasBytes;
	}

	public static function get_residentAtlasBytes():Int {
		return _residentAtlasBytes;
	}

	public static function get_residentAtlasPageCount():Int {
		return _residentAtlases.length;
	}

	public static function touchResidentAtlas(atlas:AtlasObject):Void {
		if (atlas == null || atlas.isRetired) {
			return;
		}

		_residentAtlasTouchTick++;
		@:privateAccess atlas.__setLastTouchTick(_residentAtlasTouchTick);
		_recordCapturedAtlas(atlas);
	}

	public static function registerResidentAtlas(atlas:AtlasObject):Void {
		if (atlas == null || atlas.isRetired || _residentAtlases.indexOf(atlas) != -1) {
			return;
		}

		_residentAtlases.push(atlas);
		_residentAtlasBytes += atlas.byteSize;
		touchResidentAtlas(atlas);
		if (_cacheBatchDepth == 0) {
			enforceResidentAtlasBudget();
		}
	}

	public static function unregisterResidentAtlas(atlas:AtlasObject):Void {
		if (atlas == null) {
			return;
		}

		if (_residentAtlases.remove(atlas)) {
			_residentAtlasBytes -= atlas.byteSize;
			if (_residentAtlasBytes < 0) {
				_residentAtlasBytes = 0;
			}
		}

		_removeAtlasFromPinnedRequests(atlas);
	}

	public static function enforceResidentAtlasBudget():Void {
		if (_cacheBatchDepth > 0 || _maxResidentAtlasBytes <= 0) {
			return;
		}

		while (_residentAtlasBytes > _maxResidentAtlasBytes) {
			var candidate:AtlasObject = null;
			for (atlas in _residentAtlases) {
				if (atlas == null || atlas.isRetired || !atlas.isEvictable()) {
					continue;
				}

				if (candidate == null || atlas.lastTouchTick < candidate.lastTouchTick) {
					candidate = atlas;
				}
			}

			if (candidate == null || candidate.pageSet == null || !candidate.pageSet.evictAtlas(candidate)) {
				break;
			}
		}
	}

	private static function _prewarmFontCharactersInternal(font:Font, size:Int, characters:String, ?shapingSettings:TextShapingSettings, pixelRatio:Float = 1.0,
			xPhaseBucketCount:Int = 1):Void {
		var uniqueGlyphCodes:IntMap<Bool> = new IntMap();
		for (glyph in _resolvePrewarmGlyphs(font, characters)) {
			var glyphCode:Int = cast glyph;
			if (glyphCode < 0 || uniqueGlyphCodes.exists(glyphCode)) {
				continue;
			}

			uniqueGlyphCodes.set(glyphCode, true);
			for (phaseBucket in 0...xPhaseBucketCount) {
				font.getGlyphTileInfo(cast(glyphCode, Glyph), size, pixelRatio, phaseBucket, xPhaseBucketCount, shapingSettings);
			}
		}
	}

	private static function _resolvePrewarmGlyphs(font:Font, characters:String):Array<Glyph> {
		#if (js && html5)
		// Canvas rendering keys its raster cache by character, not native glyph index.
		return [for (index in 0...characters.length) if (characters.charCodeAt(index) >= 33) (cast characters.charCodeAt(index):Glyph)];
		#else
		if (font._font == null) return [];
		// Keep the public character-set API, but resolve the native font's cmap once.
		// Glyph 0 (.notdef) is valid: unsupported characters can share that cache entry.
		var glyphs = font._font.getGlyphs(~/[\x00-\x20]/g.replace(characters, ""));
		return glyphs != null ? glyphs : [];
		#end
	}

	private static function _captureTouchedAtlases(callback:Void->Void):Array<AtlasObject> {
		_beginAtlasCapture();
		try {
			callback();
		} catch (error:Dynamic) {
			_endAtlasCapture();
			throw error;
		}
		return _endAtlasCapture();
	}

	private static function _beginAtlasCapture():Void {
		_atlasCaptureDepth++;
		if (_atlasCaptureDepth == 1) {
			_capturedAtlases = new ObjectMap();
		}
	}

	private static function _endAtlasCapture():Array<AtlasObject> {
		if (_atlasCaptureDepth <= 0) {
			return [];
		}

		_atlasCaptureDepth--;
		if (_atlasCaptureDepth > 0) {
			return [];
		}

		var result:Array<AtlasObject> = [];
		if (_capturedAtlases != null) {
			for (atlas in _capturedAtlases.keys()) {
				if (atlas != null && !atlas.isRetired) {
					result.push(atlas);
				}
			}
		}

		_capturedAtlases = null;
		return result;
	}

	private static function _recordCapturedAtlas(atlas:AtlasObject):Void {
		if (_atlasCaptureDepth <= 0 || _capturedAtlases == null || atlas == null || atlas.isRetired) {
			return;
		}

		_capturedAtlases.set(atlas, true);
	}

	private static function _registerPinnedRequest(requestKey:String, atlases:Array<AtlasObject>):Void {
		if (requestKey == null || requestKey.length == 0) {
			return;
		}

		_releasePinnedRequest(requestKey);
		if (atlases == null || atlases.length == 0) {
			return;
		}

		var uniqueAtlases:Array<AtlasObject> = [];
		var seenAtlases:ObjectMap<AtlasObject, Bool> = new ObjectMap();
		for (atlas in atlases) {
			if (atlas == null || atlas.isRetired || seenAtlases.exists(atlas)) {
				continue;
			}

			seenAtlases.set(atlas, true);
			atlas.pin();
			uniqueAtlases.push(atlas);
		}

		if (uniqueAtlases.length > 0) {
			_pinnedAtlasRequests.set(requestKey, uniqueAtlases);
		}
	}

	private static function _releasePinnedRequest(requestKey:String):Void {
		if (requestKey == null || requestKey.length == 0) {
			return;
		}

		var pinnedAtlases:Array<AtlasObject> = _pinnedAtlasRequests.get(requestKey);
		if (pinnedAtlases == null) {
			return;
		}

		_pinnedAtlasRequests.remove(requestKey);
		for (atlas in pinnedAtlases) {
			if (atlas != null && !atlas.isRetired) {
				atlas.unpin();
			}
		}
	}

	private static function _removeAtlasFromPinnedRequests(atlas:AtlasObject):Void {
		if (atlas == null) {
			return;
		}

		var emptiedKeys:Array<String> = [];
		for (requestKey in _pinnedAtlasRequests.keys()) {
			var pinnedAtlases:Array<AtlasObject> = _pinnedAtlasRequests.get(requestKey);
			if (pinnedAtlases == null) {
				continue;
			}

			pinnedAtlases = [for (entry in pinnedAtlases) if (entry != null && entry != atlas && !entry.isRetired) entry];
			if (pinnedAtlases.length == 0) {
				emptiedKeys.push(requestKey);
			} else {
				_pinnedAtlasRequests.set(requestKey, pinnedAtlases);
			}
		}

		for (requestKey in emptiedKeys) {
			_pinnedAtlasRequests.remove(requestKey);
		}
	}

	private static function _buildPrewarmRequestKey(font:Font, size:Int, characters:String, ?shapingSettings:TextShapingSettings, pixelRatio:Float = 1.0,
			xPhaseBucketCount:Int = -1):String {
		var resolvedSettings:TextShapingSettings = TextShapingSettings.resolve(shapingSettings);
		var resolvedPhaseBucketCount:Int = _resolvePhaseBucketCount(xPhaseBucketCount, resolvedSettings);
		var resolvedPixelRatio:Float = pixelRatio < 1.0 || Math.isNaN(pixelRatio) ? 1.0 : pixelRatio;
		var fontKey:String = font != null ? font._cacheKey : "null-font";
		var textHash:String = Md5.encode(characters != null ? characters : "");
		return "prewarm|"
			+ fontKey
			+ "|" + size
			+ "|" + Std.int(Math.round(resolvedPixelRatio * 1000.0))
			+ "|" + resolvedPhaseBucketCount
			+ "|" + Std.string(resolvedSettings.antiAliasType)
			+ "|" + Std.int(Math.round(resolvedSettings.sharpness))
			+ "|" + Std.int(Math.round(resolvedSettings.thickness))
			+ "|" + textHash;
	}

	private static function _resolvePhaseBucketCount(xPhaseBucketCount:Int, ?shapingSettings:TextShapingSettings):Int {
		if (xPhaseBucketCount > 1) {
			return xPhaseBucketCount;
		}

		#if (js && html5)
		var resolvedSettings:TextShapingSettings = TextShapingSettings.resolve(shapingSettings);
		if (!resolvedSettings.allowsHtml5PhaseBuckets()) {
			return 1;
		}

		return Html5GlyphRasterizer.X_PHASE_BUCKET_COUNT;
		#else
		return 1;
		#end
	}

	#if (js && html5)
	private static function _installAtlasInspectorHooks():Void {
		if (_inspectorHooksInstalled) {
			return;
		}

		_inspectorHooksInstalled = true;
		Reflect.setField(Browser.window, "__dumpTextRendererAtlases", function():Void {
			GlyphCacheManager.showAtlasInspector();
		});
	}

	private static function _renderAtlasInspector():Void {
		var document = Browser.document;
		if (document == null || document.body == null) {
			return;
		}

		var container:DivElement = cast document.getElementById(INSPECTOR_CONTAINER_ID);
		if (container == null) {
			container = cast document.createElement("div");
			container.id = INSPECTOR_CONTAINER_ID;
			container.setAttribute("style",
				"position:fixed;right:8px;bottom:8px;z-index:2147483647;max-width:40vw;max-height:60vh;overflow:auto;" +
				"padding:10px;background:rgba(255,255,255,0.98);border:1px solid #999;box-shadow:0 4px 18px rgba(0,0,0,0.25);" +
				"font:12px/1.3 Consolas, monospace;color:#111;");
			document.body.appendChild(container);
		}

		container.innerHTML = "";

		var heading:Element = document.createElement("div");
		heading.textContent = "Text Renderer Atlas Dump";
		heading.setAttribute("style", "font-weight:bold;margin-bottom:8px;");
		container.appendChild(heading);

		var subtitle:Element = document.createElement("div");
		subtitle.textContent = "Live atlas pages shown as alpha preview. Also callable from console: window.__dumpTextRendererAtlases()";
		subtitle.setAttribute("style", "margin-bottom:10px;color:#555;");
		container.appendChild(subtitle);

		var pageCount:Int = 0;
		for (fontAtlas in _inspectorRegisteredAtlases) {
			pageCount += @:privateAccess fontAtlas._appendDebugAtlasPages(container);
		}

		if (pageCount == 0) {
			var empty:Element = document.createElement("div");
			empty.textContent = "No atlas pages have been generated yet.";
			empty.setAttribute("style", "color:#777;");
			container.appendChild(empty);
		}
	}

	private static function _removeAtlasInspector():Void {
		var document = Browser.document;
		if (document == null) {
			return;
		}

		var container:Null<Element> = document.getElementById(INSPECTOR_CONTAINER_ID);
		if (container != null && container.parentNode != null) {
			container.parentNode.removeChild(container);
		}
	}
	#end
}
