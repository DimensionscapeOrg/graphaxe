package gx.rendering;

import gx.textures.TextureData;
import gx.textures.TexturePreparationStep;

/** Optional explicit CPU-RGBA 2D preparation, outside rendering. Frozen unpublished backing
 * only. Allocation is an indivisible, allocation-only step; row uploads follow on later calls.
 * The caller must not sample until complete. Cancellation does not dispose the CPU source.
 */
interface ITexturePreparationContext {
	function prepareTextureData(data:TextureData, maxUploadBytes:Int):TexturePreparationStep;
	function cancelTexturePreparation(data:TextureData):Void;
}
