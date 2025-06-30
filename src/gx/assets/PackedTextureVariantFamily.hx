package gx.assets;

/**
 * Known packed texture compression families emitted by the build pipeline.
 */
abstract PackedTextureVariantFamily(String) from String to String
{
	/** Uncompressed image payload. */
	public static inline final RAW:PackedTextureVariantFamily = "raw";
	/** ASTC-compressed texture payload. */
	public static inline final ASTC:PackedTextureVariantFamily = "astc";
	/** BC7-compressed texture payload. */
	public static inline final BC7:PackedTextureVariantFamily = "bc7";
}
