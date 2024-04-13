package gx.rendering;

import gx.textures.Texture;

/**
 * Offscreen framebuffer target bound to a {@link gx.textures.RenderTexture}.
 */
class RenderTarget
{
	/** Native target height in pixels. */
	public var height(default, null):Int;
	/** Requested multisample count for this target. `1` keeps the single-sample path. */
	public var sampleCount(default, null):Int;
	/** Texture that exposes the target contents to the display tree. */
	public var texture(default, null):Texture;
	/** Whether the target allocates a depth-stencil buffer. */
	public var useDepthStencil(default, null):Bool;
	/** Native target width in pixels. */
	public var width(default, null):Int;
	@:allow(gx._internal.lime.rendering.GLRenderContext)
	@:allow(gx._internal.lime.rendering.VulkanRenderContext)
	private var __nativeHandle:Dynamic;

	/**
	 * Creates render-target metadata.
	 *
	 * @param width Native width in pixels.
	 * @param height Native height in pixels.
	 * @param texture Texture that exposes the target contents.
	 * @param useDepthStencil Whether a depth-stencil buffer should be allocated.
	 * @param sampleCount Requested multisample count. Values below `2` keep the single-sample path.
	 */
	public function new(width:Int, height:Int, texture:Texture, useDepthStencil:Bool = true, sampleCount:Int = 1)
	{
		this.width = width;
		this.height = height;
		this.texture = texture;
		this.useDepthStencil = useDepthStencil;
		this.sampleCount = sampleCount > 1 ? sampleCount : 1;
	}
}
