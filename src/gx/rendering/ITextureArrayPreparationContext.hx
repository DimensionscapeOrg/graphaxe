package gx.rendering;

import gx.textures.TextureArrayFamily;
import gx.textures.TextureArrayPreparationStep;

/** Optional low-level capability, not a residency policy. Frozen source families; compressed support
 * and GPU-only reload support are reported by ITextureArraySourcePreparationContext.
 * Storage allocation is indivisible; the GL adapter reports it in an allocation-only call.
 * Later calls bound texel uploads. An optional absolute TimeTools.nowSeconds() deadline
 * cooperatively yields between source/transfer operations; it cannot interrupt IO or driver calls.
 * Omit it for explicit byte-only preparation. A yielded step can report no bytes and remain incomplete.
 * Name/setup work may yield before storage exists (`allocationPending`); retry with the same
 * family. Reservations are caller-owned; allocatedBytes counts only verified native storage.
 * Call outside rendering. Never submit an unpublished family until complete. Cancellation owns no sources.
 */
interface ITextureArrayPreparationContext {
	function prepareTextureArray(family:TextureArrayFamily, maxUploadBytes:Int, ?deadline:Float):TextureArrayPreparationStep;
	function cancelTextureArrayPreparation(family:TextureArrayFamily):Void;
}
