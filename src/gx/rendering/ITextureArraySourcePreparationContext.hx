package gx.rendering;

import gx.textures.TextureData;

/** Optional format/source capability for the existing staged array transport. No residency policy.
 * Covers retained pixels/blocks and independently reloadable GPU-only sources. Queries do not
 * open sources, allocate, upload or initialize the context; check after normal initialization.
 */
interface ITextureArraySourcePreparationContext extends ITextureArrayPreparationContext {
	function supportsTextureArraySource(data:TextureData):Bool;
}
