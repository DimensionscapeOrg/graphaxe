package gx.rendering;

import gx.textures.TextureData;
import gx.textures.TextureArrayPreparationStep;

/** Optional in-place refresh of one CPU RGBA layer in an already-prepared array.
 * Call outside rendering. The publisher must stop submitting this layer until complete;
 * unchanged peers can still use the family. No new texture storage is allocated.
 * Cancellation restores ordinary lazy upload behavior, not the previous GPU pixels.
 */
interface ITextureArrayRefreshContext {
	function refreshTextureArrayLayer(data:TextureData, maxUploadBytes:Int):TextureArrayPreparationStep;
	function cancelTextureArrayLayerRefresh(data:TextureData):Void;
}
