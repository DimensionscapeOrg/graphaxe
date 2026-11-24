package gx.assets;

import gx.math.Rectangle;

/**
 * Entry metadata describing a generated or manually registered asset.
 */
class AssetCatalogEntry
{
	/** Optional generated alias used by higher-level typed refs. */
	public var alias:String;
	/** Cache residency hint for the asset manager. */
	public var cacheHint:AssetCacheHint;
	/** Source kind used when a decoder transforms one asset into another. */
	public var decoderSource:AssetKind;
	/** Static method path used by a generated decoder hook. */
	public var decoderMethodPath:String;
	/** Haxe type name returned by a generated decoder hook. */
	public var decoderTypeName:String;
	/** Whether a sub-texture is drawn as its file mirrored left to right. */
	public var flipX:Bool = false;
	/** Whether a sub-texture is drawn as its file mirrored top to bottom. */
	public var flipY:Bool = false;
	/** The whole picture's rectangle around what its file keeps of it, for a sub-texture the build cropped, or `null`. */
	public var frame:Rectangle;
	/** Catalog entry id. */
	public var id:Int;
	/** Primary asset kind. */
	public var kind:AssetKind;
	/** Logical catalog path. */
	public var logicalPath:String;
	/** Runtime manifest JSON path for manifest-backed roots. */
	public var manifestPath:String;
	/** Optional resident source entry id for companion assets. */
	public var residentId:Int;
	/** Runtime path used for loading. */
	public var runtimePath:String;
	/** Original source path in the project. */
	public var sourcePath:String;
	/** Sub-texture name when the entry resolves through an atlas. A sub-texture with none is a view of its resident texture. */
	public var subTextureName:String;
	/** Packed texture variants emitted for this entry. */
	public var textureVariants:Array<PackedTextureVariant>;
	/** Companion texture path for atlas/font/particle assets. */
	public var texturePath:String;
	/** Companion XML path for atlas/font/particle assets. */
	public var xmlPath:String;

	/** Creates an asset catalog entry with sensible defaults. */
	public function new()
	{
		cacheHint = AssetCacheHint.AUTO;
		decoderSource = null;
		kind = AssetKind.BYTES;
		residentId = -1;
		textureVariants = [];
	}
}
