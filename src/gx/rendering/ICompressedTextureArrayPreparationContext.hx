package gx.rendering;

import gx.textures.TextureData;

/** Optional format/layout capability for the existing staged array transport. No packing policy.
 * Cached after normal context initialization; querying it does not upload, allocate or enable GL.
 */
interface ICompressedTextureArrayPreparationContext extends ITextureArrayPreparationContext {
	function supportsCompressedTextureArray(data:TextureData):Bool;
}
