package gx._internal.lime.rendering;

import gx.display.BlendMode;
import lime.graphics.opengl.GLFramebuffer;

/** Reused tracked target state; no driver queries or per-draw arrays. */
class ManagedDrawState {
	public var framebuffer:GLFramebuffer;
	public var target:RenderTargetHandle;
	public var blend:BlendMode;
	public var mask:Bool = false;
	public var maskShapeOp:Int = 0;
	public var stencil:Int = 0;
	public var x:Int = 0;
	public var y:Int = 0;
	public var width:Int = 0;
	public var height:Int = 0;
	public var scissor:Bool = false;
	public var scissorX:Int = 0;
	public var scissorY:Int = 0;
	public var scissorWidth:Int = 0;
	public var scissorHeight:Int = 0;
	public var red:Bool = true;
	public var green:Bool = true;
	public var blue:Bool = true;
	public var alpha:Bool = true;
	public function new() {}
	public function release():Void { framebuffer = null; target = null; blend = null; }
}
