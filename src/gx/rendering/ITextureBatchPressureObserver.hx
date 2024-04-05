package gx.rendering;

import gx.textures.Texture;

/** Optional complete, ordered compatible submission windows containing texture-capacity breaks.
 * Consecutive identical payload uses may be collapsed; other ordering remains intact. Windows
 * stop at non-capacity barriers. Truncated/unsupported windows are not delivered. Lists are
 * borrowed for this callback only; do not mutate, pack or retain them. Not GX packing policy.
 * Without this observer there is no window collection, allocation or texture scan.
 */
interface ITextureBatchPressureObserver {
	function getTextureEvidenceLimit():Int;
	function textureCapacityReached(textures:Array<Texture>, capacity:Int, breaks:Int):Void;
}
