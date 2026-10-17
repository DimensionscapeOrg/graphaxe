package gx.assets;

/**
 * Known packed texture compression families emitted by the build pipeline.
 */
abstract PackedTextureVariantFamily(String) from String to String
{
	/** Uncompressed image payload. */
	public static inline final RAW:PackedTextureVariantFamily = "raw";
	/** Cooked, byte-preserving RGBA8 KTX2 payload; does not require GPU compression support. */
	public static inline final RGBA8_KTX2:PackedTextureVariantFamily = "rgba8_ktx2";
	/** ASTC-compressed texture payload. */
	public static inline final ASTC:PackedTextureVariantFamily = "astc";
	/** BC7-compressed texture payload. */
	public static inline final BC7:PackedTextureVariantFamily = "bc7";
}
