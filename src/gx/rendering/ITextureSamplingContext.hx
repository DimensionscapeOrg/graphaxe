package gx.rendering;

/** Optional per-source sampling transport. Bounds and logical texel scale remain
 * independent of the backing page selected by the batcher. */
interface ITextureSamplingContext {
	function supportsTextureSamplingData():Bool;
}
