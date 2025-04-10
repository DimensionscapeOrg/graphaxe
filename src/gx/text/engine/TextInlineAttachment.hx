package gx.text.engine;

import haxe.ds.StringMap;
import StringTools;
import lime.graphics.Image;
import lime.utils.Assets;
import lime.utils.AssetType;
import gx.display.BitmapData;
import gx.math.Rectangle;
import gx.runtime.GraphaxeRuntime;
import gx.text._internal.TextTileset;

/**
 * Represents one inline non-text object embedded inside shaped gx.text.
 *
 * The current built-in attachment type is an image produced from HTML `<img>` content.
 */
class TextInlineAttachment {
	/** Built-in attachment type used for inline images. */
	public static inline var TYPE_IMAGE:String = "image";
	/** Object replacement character inserted into the logical text stream. */
	public static inline var OBJECT_REPLACEMENT_CHAR:String = "\uFFFC";
	/** Align the bottom of the attachment to the text baseline. */
	public static inline var VERTICAL_ALIGN_BASELINE:String = "baseline";
	/** Center the attachment against the surrounding text line. */
	public static inline var VERTICAL_ALIGN_MIDDLE:String = "middle";

	private static var _bitmapDataCache:StringMap<BitmapData> = new StringMap();
	private static var _tilesetCache:StringMap<TextTileset> = new StringMap();
	private static inline var ASSET_ID_PREFIX:String = "id:";

	/** Attachment type identifier. */
	public var type(default, null):String;
	/** Original source string used to resolve the attachment. */
	public var source(default, null):String;
	/** Resolved asset id, when available. */
	public var assetId(default, null):String;
	/** Layout width in pixels. */
	public var width(default, null):Float;
	/** Layout height in pixels. */
	public var height(default, null):Float;
	/** Vertical alignment relative to the text baseline. */
	public var verticalAlign(default, null):String;

	/** Creates a new inline attachment record. */
	public function new(type:String, source:String, assetId:String, width:Float, height:Float, verticalAlign:String = VERTICAL_ALIGN_BASELINE) {
		this.type = type;
		this.source = source;
		this.assetId = assetId;
		this.width = width;
		this.height = height;
		this.verticalAlign = _normalizeVerticalAlign(verticalAlign);
	}

	/** Returns whether two attachments are equivalent for layout and caching purposes. */
	public static function equals(left:Null<TextInlineAttachment>, right:Null<TextInlineAttachment>):Bool {
		if (left == right) {
			return true;
		}

		if (left == null || right == null) {
			return false;
		}

		return left.type == right.type
			&& left.source == right.source
			&& left.assetId == right.assetId
			&& left.verticalAlign == right.verticalAlign
			&& Math.abs(left.width - right.width) <= 0.0001
			&& Math.abs(left.height - right.height) <= 0.0001;
	}

	/** Resolves an inline image attachment from an asset-like source string.
	 *
	 * Prefix `src` with `id:` to resolve an exact Graphaxe/Lime asset id without path fallbacks.
	 */
	public static function resolveImage(source:String, requestedWidth:Null<Float>, requestedHeight:Null<Float>, verticalAlign:String = VERTICAL_ALIGN_BASELINE):Null<TextInlineAttachment> {
		var assetId:String = _resolveImageAssetId(source);
		if (assetId == null) {
			return null;
		}

		var bitmapData:BitmapData = _getBitmapData(assetId);
		if (bitmapData == null || bitmapData.width <= 0 || bitmapData.height <= 0) {
			return null;
		}

		var resolvedWidth:Null<Float> = _sanitizeDimension(requestedWidth);
		var resolvedHeight:Null<Float> = _sanitizeDimension(requestedHeight);
		if (resolvedWidth == null && resolvedHeight == null) {
			resolvedWidth = bitmapData.width;
			resolvedHeight = bitmapData.height;
		} else if (resolvedWidth == null) {
			resolvedWidth = resolvedHeight * (bitmapData.width / bitmapData.height);
		} else if (resolvedHeight == null) {
			resolvedHeight = resolvedWidth * (bitmapData.height / bitmapData.width);
		}

		if (resolvedWidth == null || resolvedHeight == null || resolvedWidth <= 0.0 || resolvedHeight <= 0.0) {
			return null;
		}

		return new TextInlineAttachment(TYPE_IMAGE, source, assetId, resolvedWidth, resolvedHeight, verticalAlign);
	}

	/** Clears cached inline image data for a runtime asset id after the caller replaces that asset. */
	public static function invalidateImage(assetId:String):Void {
		if (assetId == null) {
			return;
		}

		var normalizedId:String = _normalizeExplicitAssetId(assetId);
		if (normalizedId == null || normalizedId.length == 0) {
			return;
		}

		_bitmapDataCache.remove(normalizedId);
		_tilesetCache.remove(normalizedId);
	}

	/** Returns a single-tile tileset for rendering this attachment, if it can be resolved. */
	public function getTileset():Null<TextTileset> {
		if (assetId == null || assetId.length == 0) {
			return null;
		}

		var cachedTileset:TextTileset = _tilesetCache.get(assetId);
		if (cachedTileset != null) {
			return cachedTileset;
		}

		var bitmapData:BitmapData = _getBitmapData(assetId);
		if (bitmapData == null) {
			return null;
		}

		var tileset:TextTileset = new TextTileset(bitmapData, [new Rectangle(0, 0, bitmapData.width, bitmapData.height)]);
		_tilesetCache.set(assetId, tileset);
		return tileset;
	}

	private static function _resolveImageAssetId(source:String):Null<String> {
		if (source == null) {
			return null;
		}

		var trimmedSource:String = StringTools.trim(source);
		if (trimmedSource.length == 0) {
			return null;
		}

		var explicitAssetId:String = _normalizeExplicitAssetId(trimmedSource);
		if (explicitAssetId != null) {
			return _canResolveImageAssetId(explicitAssetId) ? explicitAssetId : null;
		}

		if (Assets.exists(trimmedSource, AssetType.IMAGE)) {
			return trimmedSource;
		}

		var normalizedSource:String = trimmedSource;
		var lowerSource:String = trimmedSource.toLowerCase();
		if (StringTools.startsWith(lowerSource, "app:/")) {
			normalizedSource = trimmedSource.substr("app:/".length);
		}
		if (normalizedSource.length > 0 && normalizedSource.charCodeAt(0) == "/".code) {
			normalizedSource = normalizedSource.substr(1);
		}
		if (Assets.exists(normalizedSource, AssetType.IMAGE)) {
			return normalizedSource;
		}

		if (!StringTools.startsWith(normalizedSource, "assets/")) {
			var assetSource:String = "assets/" + normalizedSource;
			if (Assets.exists(assetSource, AssetType.IMAGE)) {
				return assetSource;
			}
		}

		return null;
	}

	private static function _getBitmapData(assetId:String):Null<BitmapData> {
		if (assetId == null || assetId.length == 0) {
			return null;
		}

		var cachedBitmapData:BitmapData = _bitmapDataCache.get(assetId);
		if (cachedBitmapData != null) {
			return cachedBitmapData;
		}

		var runtime:GraphaxeRuntime = GraphaxeRuntime.current;
		if (runtime != null && runtime.assets != null) {
			var runtimeBitmapData:BitmapData = runtime.assets.getBitmapData(assetId);
			if (runtimeBitmapData != null) {
				_bitmapDataCache.set(assetId, runtimeBitmapData);
				return runtimeBitmapData;
			}

			var runtimeTexture = runtime.assets.getTexture(assetId);
			if (runtimeTexture != null) {
				var runtimeTextureBitmapData:BitmapData = BitmapData.fromTexture(runtimeTexture, true);
				if (runtimeTextureBitmapData != null) {
					_bitmapDataCache.set(assetId, runtimeTextureBitmapData);
					return runtimeTextureBitmapData;
				}
			}
		}

		if (!Assets.exists(assetId, AssetType.IMAGE)) {
			return null;
		}

		var image:Image = null;
		try {
			image = Assets.getImage(assetId);
		}
		catch (_:Dynamic) {
			return null;
		}
		if (image == null) {
			return null;
		}

		var bitmapData:BitmapData = BitmapData.fromImage(image, false);
		_bitmapDataCache.set(assetId, bitmapData);
		return bitmapData;
	}

	private static function _sanitizeDimension(value:Null<Float>):Null<Float> {
		if (value == null || Math.isNaN(value) || value <= 0.0) {
			return null;
		}

		return value;
	}

	private static function _normalizeExplicitAssetId(source:String):Null<String> {
		if (source == null) {
			return null;
		}

		var trimmedSource:String = StringTools.trim(source);
		if (!StringTools.startsWith(trimmedSource.toLowerCase(), ASSET_ID_PREFIX)) {
			return null;
		}

		return StringTools.trim(trimmedSource.substr(ASSET_ID_PREFIX.length));
	}

	private static function _normalizeVerticalAlign(value:String):String {
		var normalized = value == null ? "" : StringTools.trim(value).toLowerCase();
		return normalized == VERTICAL_ALIGN_MIDDLE ? VERTICAL_ALIGN_MIDDLE : VERTICAL_ALIGN_BASELINE;
	}

	private static function _canResolveImageAssetId(assetId:String):Bool {
		if (assetId == null || assetId.length == 0) {
			return false;
		}

		var runtime:GraphaxeRuntime = GraphaxeRuntime.current;
		if (runtime != null && runtime.assets != null) {
			if (runtime.assets.getBitmapData(assetId) != null || runtime.assets.getTexture(assetId) != null) {
				return true;
			}
		}

		return Assets.exists(assetId, AssetType.IMAGE);
	}
}


