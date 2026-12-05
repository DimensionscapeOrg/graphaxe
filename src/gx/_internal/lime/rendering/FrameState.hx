package gx._internal.lime.rendering;

import lime.graphics.opengl.GLFramebuffer;

class FrameState
{
	public var framebuffer(default, null):GLFramebuffer;
	public var clipDepth(default, null):Int;
	public var maskDrawMode(default, null):Bool;
	public var maskShapeOp(default, null):Int;
	public var renderTargetHandle(default, null):RenderTargetHandle;
	public var scissorEnabled(default, null):Bool;
	public var scissorHeight(default, null):Int;
	public var scissorWidth(default, null):Int;
	public var scissorX(default, null):Int;
	public var scissorY(default, null):Int;
	public var stencilReference(default, null):Int;
	public var viewportHeight(default, null):Int;
	public var viewportWidth(default, null):Int;
	public var viewportX(default, null):Int;
	public var viewportY(default, null):Int;

	public function new(framebuffer:GLFramebuffer, maskDrawMode:Bool, maskShapeOp:Int, renderTargetHandle:RenderTargetHandle, scissorEnabled:Bool, scissorHeight:Int, scissorWidth:Int,
			scissorX:Int, scissorY:Int, stencilReference:Int, viewportHeight:Int, viewportWidth:Int, viewportX:Int, viewportY:Int, clipDepth:Int)
	{
		this.clipDepth = clipDepth;
		this.framebuffer = framebuffer;
		this.maskDrawMode = maskDrawMode;
		this.maskShapeOp = maskShapeOp;
		this.renderTargetHandle = renderTargetHandle;
		this.scissorEnabled = scissorEnabled;
		this.scissorHeight = scissorHeight;
		this.scissorWidth = scissorWidth;
		this.scissorX = scissorX;
		this.scissorY = scissorY;
		this.stencilReference = stencilReference;
		this.viewportHeight = viewportHeight;
		this.viewportWidth = viewportWidth;
		this.viewportX = viewportX;
		this.viewportY = viewportY;
	}
}
