package gx.rendering;

import gx.textures.Texture;

/** Optional richer pressure callback. The batcher invokes this instead of the
 * legacy callback when implemented. Textures are borrowed for the callback only;
 * the immutable capability value may be retained. No resource mutation is allowed. */
interface ITextureBatchCapabilityObserver extends ITextureBatchPressureObserver {
	function textureCapacityReachedWithCapabilities(textures:Array<Texture>,capacity:Int,breaks:Int,capabilities:TextureBatchCapabilities):Void;
}
