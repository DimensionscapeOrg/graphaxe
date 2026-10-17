package gx.rendering;

/** Optional source-backed upload capability. Backends without it keep their existing loaders. */
interface ITextureUploadContext extends ITextureGenerationContext
{
	/** Metadata-only guard for the owning renderer's frame and offscreen scopes. */
	function isFrameActive():Bool;
	/** Safe-boundary initialization/recovery on the owning current context, never inside rendering. */
	function prepareTextureUploads():Void;
	/** Cached capability; no GL calls. Compressed support is known after normal context initialization. */
	function supportsTextureUpload(spec:TextureUploadSpec):Bool;
	/** Allocates unpublished storage. Allocation is an indivisible driver operation. */
	function beginTextureUpload(spec:TextureUploadSpec):ITextureUploadSession;
}
