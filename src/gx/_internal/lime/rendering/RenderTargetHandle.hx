package gx._internal.lime.rendering;

import lime.graphics.opengl.GLFramebuffer;
import lime.graphics.opengl.GLRenderbuffer;
import gx.rendering.TextureHandle;

class RenderTargetHandle
{
	public var colorBuffer(default, null):GLRenderbuffer;
	/** `null` for one that has none. What is drawn into can be given one later. */
	@:allow(gx._internal.lime.rendering.GLRenderContext)
	public var depthStencilBuffer(default, null):GLRenderbuffer;
	public var framebuffer(default, null):GLFramebuffer;
	public var resolveDirty:Bool;
	public var resolveFramebuffer(default, null):GLFramebuffer;
	public var sampleCount(default, null):Int;
	public var textureHandle(default, null):TextureHandle;

	public function new(depthStencilBuffer:GLRenderbuffer, framebuffer:GLFramebuffer, textureHandle:TextureHandle, colorBuffer:GLRenderbuffer = null,
			resolveFramebuffer:GLFramebuffer = null, sampleCount:Int = 1)
	{
		this.colorBuffer = colorBuffer;
		this.depthStencilBuffer = depthStencilBuffer;
		this.framebuffer = framebuffer;
		this.textureHandle = textureHandle;
		this.resolveFramebuffer = resolveFramebuffer;
		this.sampleCount = sampleCount > 1 ? sampleCount : 1;
		resolveDirty = false;
	}
}
