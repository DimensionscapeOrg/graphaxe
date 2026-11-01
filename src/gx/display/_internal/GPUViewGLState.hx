package gx.display._internal;

#if lime
import gx._internal.lime.rendering.GLBindings;
import lime.graphics.opengl.GL;
#end

@:dox(hide)
class GPUViewGLState
{
	private static var snapshots:Array<GPUViewGLSnapshot> = [];
	private static var depth:Int = 0;

	public static function capture(?captureVertexArray:Bool):GPUViewGLSnapshot
	{
		#if !lime
		return null;
		#else
		var state = depth < snapshots.length ? snapshots[depth] : null;
		if (state == null) { state = new GPUViewGLSnapshot(); snapshots.push(state); }
		state.captureVertexArray = captureVertexArray != null ? captureVertexArray : #if (js && html5) false #else true #end;
		try captureValues(state) catch (error:Dynamic) { state.release(); throw error; }
		depth++;
		return state;
		#end
	}

	private static function captureValues(state:GPUViewGLSnapshot):Void {
		#if lime
		state.arrayBuffer = GLBindings.buffer(GL.ARRAY_BUFFER_BINDING);
		state.blendDstAlpha = Std.int(GL.getParameter(GL.BLEND_DST_ALPHA));
		state.blendDstRGB = Std.int(GL.getParameter(GL.BLEND_DST_RGB));
		state.blendEnabled = GL.isEnabled(GL.BLEND);
		state.blendEquationAlpha = Std.int(GL.getParameter(GL.BLEND_EQUATION_ALPHA));
		state.blendEquationRGB = Std.int(GL.getParameter(GL.BLEND_EQUATION_RGB));
		state.blendSrcAlpha = Std.int(GL.getParameter(GL.BLEND_SRC_ALPHA));
		state.blendSrcRGB = Std.int(GL.getParameter(GL.BLEND_SRC_RGB));
		writeBoolState(state.colorMask, GL.getParameter(GL.COLOR_WRITEMASK), 4);
		state.cullEnabled = GL.isEnabled(GL.CULL_FACE);
		state.currentProgram = GLBindings.program();
		state.depthEnabled = GL.isEnabled(GL.DEPTH_TEST);
		state.elementArrayBuffer = GLBindings.buffer(GL.ELEMENT_ARRAY_BUFFER_BINDING);
		state.framebuffer = GLBindings.framebuffer(GL.FRAMEBUFFER_BINDING);
		writeIntState(state.scissorBox, GL.getParameter(GL.SCISSOR_BOX), 4);
		state.scissorEnabled = GL.isEnabled(GL.SCISSOR_TEST);
		state.stencilEnabled = GL.isEnabled(GL.STENCIL_TEST);
		state.texture2D = GLBindings.texture(GL.TEXTURE_BINDING_2D);
		state.activeTexture = Std.int(GL.getParameter(GL.ACTIVE_TEXTURE));
		if (state.captureVertexArray) state.vertexArray = GLBindings.vertexArray();
		writeIntState(state.viewport, GL.getParameter(GL.VIEWPORT), 4);
		#end
	}

	public static function restore(state:GPUViewGLSnapshot):Void
	{
		#if lime
		if (state == null) return;
		if (depth == 0 || snapshots[depth - 1] != state)
			throw new gx.errors.StateError("GPU state snapshots must be restored in nesting order.");
		try restoreValues(state) catch (error:Dynamic) { depth--; state.release(); throw error; }
		depth--; state.release();
		#end
	}

	private static function restoreValues(state:GPUViewGLSnapshot):Void {
		#if lime

		GL.useProgram(cast state.currentProgram);
		GL.bindFramebuffer(GL.FRAMEBUFFER, cast state.framebuffer);
		if (state.captureVertexArray) GL.bindVertexArray(cast state.vertexArray);
		GL.bindBuffer(GL.ARRAY_BUFFER, cast state.arrayBuffer);
		GL.bindBuffer(GL.ELEMENT_ARRAY_BUFFER, cast state.elementArrayBuffer);
		GL.activeTexture(state.activeTexture);
		GL.bindTexture(GL.TEXTURE_2D, cast state.texture2D);

		if (state.blendEnabled) GL.enable(GL.BLEND); else GL.disable(GL.BLEND);
		if (state.cullEnabled) GL.enable(GL.CULL_FACE); else GL.disable(GL.CULL_FACE);
		if (state.depthEnabled) GL.enable(GL.DEPTH_TEST); else GL.disable(GL.DEPTH_TEST);
		if (state.stencilEnabled) GL.enable(GL.STENCIL_TEST); else GL.disable(GL.STENCIL_TEST);
		if (state.scissorEnabled) GL.enable(GL.SCISSOR_TEST); else GL.disable(GL.SCISSOR_TEST);

		GL.blendEquationSeparate(state.blendEquationRGB, state.blendEquationAlpha);
		GL.blendFuncSeparate(state.blendSrcRGB, state.blendDstRGB, state.blendSrcAlpha, state.blendDstAlpha);
		GL.colorMask(state.colorMask[0], state.colorMask[1], state.colorMask[2], state.colorMask[3]);
		GL.viewport(state.viewport[0], state.viewport[1], state.viewport[2], state.viewport[3]);
		GL.scissor(state.scissorBox[0], state.scissorBox[1], state.scissorBox[2], state.scissorBox[3]);
		#end
	}

	private static function writeIntState(target:Array<Int>, value:Dynamic, length:Int):Void
	{
		// Native Lime returns an Int32Array abstract, not a dynamic Haxe Array.
		// Typed indexing is required to read its backing buffer on hxcpp.
		#if lime
		var values:lime.utils.Int32Array = cast value;
		#else
		var values:Array<Int> = cast value;
		#end
		for (index in 0...length)
		{
			target[index] = values[index];
		}
	}

	private static function writeBoolState(target:Array<Bool>, value:Dynamic, length:Int):Void
	{
		var values:Array<Bool> = cast value;
		for (index in 0...length)
		{
			target[index] = values[index];
		}
	}
}

private class GPUViewGLSnapshot
{
	public var activeTexture:Int = 0;
	public var arrayBuffer:Dynamic;
	public var blendDstAlpha:Int = 0;
	public var blendDstRGB:Int = 0;
	public var blendEnabled:Bool = false;
	public var blendEquationAlpha:Int = 0;
	public var blendEquationRGB:Int = 0;
	public var blendSrcAlpha:Int = 0;
	public var blendSrcRGB:Int = 0;
	public var colorMask:Array<Bool> = [true, true, true, true];
	public var cullEnabled:Bool = false;
	public var currentProgram:Dynamic;
	public var depthEnabled:Bool = false;
	public var elementArrayBuffer:Dynamic;
	public var framebuffer:Dynamic;
	public var scissorBox:Array<Int> = [0, 0, 0, 0];
	public var scissorEnabled:Bool = false;
	public var stencilEnabled:Bool = false;
	public var texture2D:Dynamic;
	public var captureVertexArray:Bool = false;
	public var vertexArray:Dynamic;
	public var viewport:Array<Int> = [0, 0, 0, 0];

	public function new() {}
	public function release():Void {
		arrayBuffer = currentProgram = elementArrayBuffer = framebuffer = texture2D = null;
		vertexArray = null;
	}
}
