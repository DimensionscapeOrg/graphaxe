package gx.rendering;

/**
 * Texture batching strategy chosen by the renderer.
 */
enum abstract TextureBatchMode(Int) from Int to Int
{
	/** Single-texture batches. */
	var SINGLE = 0;
	/** Multi-sampler batches using multiple texture slots. */
	var MULTI_SAMPLER = 1;
	/** Texture-array batches using array-texture layers. */
	var TEXTURE_ARRAY = 2;
	/** Hybrid batches using multiple texture-array samplers plus per-vertex layers. */
	var MULTI_ARRAY_SAMPLER = 3;
}
