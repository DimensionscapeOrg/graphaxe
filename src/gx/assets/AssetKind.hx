package gx.assets;

/**
 * Canonical asset kinds used by the asset catalog and generated refs.
 */
abstract AssetKind(String) from String to String
{
	/** Texture atlas asset. */
	public static inline final ATLAS:AssetKind = "atlas";
	/** Bitmap font asset. */
	public static inline final BITMAP_FONT:AssetKind = "bitmapFont";
	/** Bitmap data asset. */
	public static inline final BITMAP_DATA:AssetKind = "bitmapData";
	/** Raw bytes asset. */
	public static inline final BYTES:AssetKind = "bytes";
	/** Embedded or runtime font asset. */
	public static inline final FONT:AssetKind = "font";
	/** JSON asset. */
	public static inline final JSON:AssetKind = "json";
	/** Manifest-backed dynamic asset root. */
	public static inline final MANIFEST:AssetKind = "manifest";
	/** Particle effect config plus texture companion asset. */
	public static inline final PARTICLE_EFFECT:AssetKind = "particleEffect";
	/** Sound asset. */
	public static inline final SOUND:AssetKind = "sound";
	/** Sub-texture entry resolved from an atlas. */
	public static inline final SUB_TEXTURE:AssetKind = "subTexture";
	/** UTF-8 text asset. */
	public static inline final TEXT:AssetKind = "text";
	/** Standalone texture asset. */
	public static inline final TEXTURE:AssetKind = "texture";
	/** XML asset. */
	public static inline final XML:AssetKind = "xml";
}
