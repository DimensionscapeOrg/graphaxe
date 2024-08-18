package gx.textures;

/**
 * Source-management policy for {@link TextureTree}.
 */
enum TextureTreePolicy
{
	/** Accept only fixed pages such as compile-time atlases or whole-page textures. */
	FIXED;

	/** Accept only managed runtime-packed entries. */
	MANAGED;

	/** Accept both fixed pages and managed runtime-packed entries in the same book. */
	HYBRID;
}
