package gx.rendering;

import gx.textures.TextureArrayFamily;
import gx.textures.TextureArrayPreparationStep;

/** Optional low-level capability, not a residency policy. Frozen CPU families; compressed support
 * is separately reported by ICompressedTextureArrayPreparationContext.
 * Storage allocation is indivisible; the GL adapter reports it in an allocation-only call.
 * Later calls bound texel uploads. Call outside
 * rendering. Never submit an unpublished family until complete. Cancellation owns no sources.
 */
interface ITextureArrayPreparationContext {
	function prepareTextureArray(family:TextureArrayFamily, maxUploadBytes:Int):TextureArrayPreparationStep;
	function cancelTextureArrayPreparation(family:TextureArrayFamily):Void;
}
