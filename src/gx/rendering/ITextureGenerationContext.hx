package gx.rendering;

/** Optional allocation-free resource invalidation signal, not a recovery policy.
 * The generation changes when this context discards its texture handles. Reading
 * it must not initialize the backend, upload textures or inspect source assets.
 */
interface ITextureGenerationContext {
	function getTextureGeneration():Int;
}
