package gx.rendering;

import haxe.io.Bytes;
import gx.textures.Texture;

/**
 * Optional capability for caches that keep many small images in one GPU texture (`gx.textures.RegionCache`).
 *
 * `allocateRegionTexture` creates GPU-only storage (no CPU pixels, single level, clamped) and publishes it at once: its
 * texels are undefined until written, so its owner samples only regions it has written. `writeTextureRegion` replaces
 * one rectangle of it in place. Both run on the owning context outside rendering. The storage does not survive context
 * loss: when `getTextureGeneration()` changes, the owner allocates again and rewrites what it needs.
 */
interface ITextureRegionWriteContext extends ITextureUploadContext
{
	/** Allocates published, GPU-only storage described by `spec` (RGBA8 or block-compressed, one level). */
	function allocateRegionTexture(spec:TextureUploadSpec):Texture;

	/**
	 * Writes `width` x `height` pixels at (`x`, `y`) of a texture from `allocateRegionTexture`, from `length` bytes of
	 * `bytes` at `offset`: tightly packed RGBA8 rows, or for block-compressed storage whole block rows, with `x`, `y`,
	 * `width` and `height` multiples of the block size (except where the region meets the texture's edge). The bytes
	 * are consumed before it returns.
	 */
	function writeTextureRegion(texture:Texture, x:Int, y:Int, width:Int, height:Int, bytes:Bytes, offset:Int, length:Int):Void;
}
