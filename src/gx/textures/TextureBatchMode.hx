package gx.textures;

/**
 * High-level batching mode shared by texture books and texture trees.
 *
 * `STANDARD` keeps pages on the normal texture path, where they can still batch through same-page
 * sharing and multi-texture slots.
 *
 * `ADVANCED` publishes compatible pages through one shared `TextureArrayFamily`. Unsupported
 * runtimes fall back automatically to `STANDARD`.
 */
enum TextureBatchMode
{
	/** Keep page textures on the normal texture path without a shared texture-array family. */
	STANDARD;
	/** Publish compatible pages through one shared `TextureArrayFamily`. */
	ADVANCED;
}
