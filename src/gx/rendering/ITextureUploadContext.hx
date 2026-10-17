package gx.rendering;

/** Optional source-backed upload capability. Backends without it keep their existing loaders. */
interface ITextureUploadContext extends ITextureGenerationContext
{
	/** Metadata-only guard for the owning renderer's frame and offscreen scopes. */
	function isFrameActive():Bool;
	/** Allocates unpublished RGBA8 storage. Allocation is an indivisible driver operation. */
	function beginTextureUpload(spec:TextureUploadSpec):ITextureUploadSession;
}
