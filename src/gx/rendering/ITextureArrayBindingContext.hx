package gx.rendering;

/** Optional external-draw array binding. Uses the backend's existing family upload/cache.
 * This is immediate residency, not budgeted preparation or an automatic packing policy.
 */
interface ITextureArrayBindingContext {
	function prepareTextureArrayBinding(family:gx.textures.TextureArrayFamily,layer:Int):TextureHandle;
}
