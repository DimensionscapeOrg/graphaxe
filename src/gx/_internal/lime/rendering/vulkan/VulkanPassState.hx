package gx._internal.lime.rendering.vulkan;

import lime.graphics.vulkan.VKFramebuffer;
import lime.graphics.vulkan.VKRenderPass;
import gx.runtime.Viewport;

/**
 * Saved Vulkan render-pass state used while nesting render-texture passes.
 */
@:dox(hide)
class VulkanPassState
{
	/** How many clips were open. Those of what was drawn into meanwhile are closed with it. */
	public var clipDepth:Int;
	public var framebuffer:VKFramebuffer;
	public var height:Int;
	public var colorWriteMask:Int;
	public var renderPass:VKRenderPass;
	public var renderTargetResource:VulkanRenderTargetResource;
	public var depthStencilResource:VulkanDepthStencilResource;
	public var maskDrawMode:Bool;
	public var scissorEnabled:Bool;
	public var scissorHeight:Int;
	public var scissorWidth:Int;
	public var scissorX:Int;
	public var scissorY:Int;
	public var stencilMode:Int;
	public var stencilPipelineReference:Int;
	public var stencilReference:Int;
	public var viewport:Viewport;
	public var width:Int;

	public function new(framebuffer:VKFramebuffer, renderPass:VKRenderPass, width:Int, height:Int,
			renderTargetResource:VulkanRenderTargetResource, depthStencilResource:VulkanDepthStencilResource, viewport:Viewport,
			scissorEnabled:Bool, scissorX:Int, scissorY:Int, scissorWidth:Int, scissorHeight:Int, maskDrawMode:Bool,
			stencilReference:Int, stencilMode:Int, stencilPipelineReference:Int, colorWriteMask:Int, clipDepth:Int)
	{
		this.framebuffer = framebuffer;
		this.renderPass = renderPass;
		this.width = width;
		this.height = height;
		this.renderTargetResource = renderTargetResource;
		this.depthStencilResource = depthStencilResource;
		this.viewport = viewport;
		this.scissorEnabled = scissorEnabled;
		this.scissorX = scissorX;
		this.scissorY = scissorY;
		this.scissorWidth = scissorWidth;
		this.scissorHeight = scissorHeight;
		this.maskDrawMode = maskDrawMode;
		this.stencilReference = stencilReference;
		this.stencilMode = stencilMode;
		this.stencilPipelineReference = stencilPipelineReference;
		this.colorWriteMask = colorWriteMask;
		this.clipDepth = clipDepth;
	}
}
