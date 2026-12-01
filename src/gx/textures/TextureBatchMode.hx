package gx.textures;

/**
 * High-level batching mode shared by texture books and texture trees.
 *
 * `STANDARD` keeps each page a texture of its own. A draw takes pages until it has as many textures as the graphics card
 * allows, which is 8 or 16 on most. Use it while a scene's pages fit in that.
 *
 * `ADVANCED` puts pages in texture arrays (`TextureArrayFamily`), each with room for a set number of pages
 * (`TextureBookOptions.layersPerFamily`). An array is one texture to a draw, and a draw takes several arrays, so small pages,
 * which waste less memory, cost no draws however many they are. It saves draws and no time besides: the same draws take a
 * little longer than from `STANDARD`. A page that comes or goes sends only itself. Where the graphics card has no
 * texture arrays, it is as `STANDARD`.
 *
 * A draw can't use an array and a texture that is in none, so put everything that is drawn among the pages in arrays too:
 * fonts through `Font.glyphTextureTree`, and a loose texture in a `TextureArrayFamily` of its own. Otherwise words and plain
 * quads between the pictures each end the batch, and `STANDARD` draws fewer.
 */
enum TextureBatchMode
{
	/** Keep page textures on the normal texture path without a shared texture-array family. */
	STANDARD;
	/** Put pages in texture arrays, as many to each as `TextureBookOptions.layersPerFamily` says. */
	ADVANCED;
}
