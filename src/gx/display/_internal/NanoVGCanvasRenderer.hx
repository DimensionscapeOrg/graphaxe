package gx.display._internal;

import haxe.ds.IntMap;
#if (cpp && windows)
import gx._internal.lime.rendering.GLBindings;
import lime.graphics.opengl.GL;
import lime.graphics.opengl.GLBuffer;
import lime.graphics.opengl.GLFramebuffer;
import lime.graphics.opengl.GLProgram;
import lime.graphics.opengl.GLTexture;
import lime.graphics.opengl.GLVertexArrayObject;
#end
import gx.display.Canvas;
import gx.gpu.GPUBackend;
import gx._internal.nanovg.NanoVGDrawContext;
import gx._internal.nanovg._internal.NanoVGHandle;
import gx._internal.nanovg._internal.NanoVGNative;
import gx.math.Rectangle;
import gx.runtime.Window;
import gx.textures.RenderTexture;
import gx.display.CanvasGradient;
import gx.utils.Color;

@:dox(hide)
class NanoVGCanvasRenderer implements CanvasRenderer implements CanvasCommandSink
{
	private static var sharedResourcesByWindowId:IntMap<NanoVGSharedResources>;
	private var activeDrawContext:NanoVGDrawContext;
	#if (cpp && windows)
	private static var sharedGLState:NanoVGGLState;
	private static var rendererRefCount:Int = 0;
	#end

	public function new()
	{
		#if (cpp && windows)
		rendererRefCount++;
		#end
	}

	public function dispose():Void
	{
		#if (cpp && windows)
		if (rendererRefCount > 0)
		{
			rendererRefCount--;
		}
		if (rendererRefCount <= 0)
		{
			releaseAllSharedResources();
		}
		#end
	}

	public function render(canvas:Canvas, commands:Array<CanvasCommand>, bounds:Rectangle, pixelScale:Float, previous:CanvasSurface):CanvasSurface
	{
		#if !(cpp && windows)
		return null;
		#else
		var runtime = canvas.resolveActiveRuntime();
		if (runtime == null) return null;
		if (runtime.getGPUBackend() != GPUBackend.OPENGL) return null;

		var resources = ensureResources(resolveResourceKey(runtime));
		if (resources == null || resources.handle == null || resources.drawContext == null) return null;

		var texture = reuseOrCreateTexture(runtime, bounds, pixelScale, previous);
		if (texture == null) return null;

		// NanoVG draws directly into the active offscreen target, so Graphaxe's deferred
		// bundle clear would otherwise execute after NanoVG and wipe the frame.
		runtime.beginRenderTextureBundle(texture, false, 0x000000, 0.0, true);
		runtime.clearCurrentRenderTarget(0x000000, 0.0, true, true);
		var state = captureGLState();
		activeDrawContext = resources.drawContext;
		resources.drawContext.beginFrame(bounds.width, bounds.height, pixelScale);
		resources.drawContext.save();
		resources.drawContext.resetTransform();
		resources.drawContext.transform(1.0, 0.0, 0.0, 1.0, -bounds.x, -bounds.y);
		CanvasCommandPlayer.replay(commands, this);
		resources.drawContext.restore();
		resources.drawContext.endFrame();
		activeDrawContext = null;
		restoreGLState(state);
		runtime.endRenderTextureBundle(texture);
		runtime.invalidateRenderStateCache();
		if (previous != null && previous.texture == texture && previous.bitmapData == null)
		{
			return previous;
		}

		return new CanvasSurface(texture, null);
		#end
	}

	public function beginPath():Void
	{
		activeDrawContext.beginPath();
	}

	public function moveTo(x:Float, y:Float):Void
	{
		activeDrawContext.moveTo(x, y);
	}

	public function lineTo(x:Float, y:Float):Void
	{
		activeDrawContext.lineTo(x, y);
	}

	public function curveTo(controlX:Float, controlY:Float, anchorX:Float, anchorY:Float):Void
	{
		activeDrawContext.curveTo(controlX, controlY, anchorX, anchorY);
	}

	public function cubicCurveTo(controlX1:Float, controlY1:Float, controlX2:Float, controlY2:Float, anchorX:Float, anchorY:Float):Void
	{
		activeDrawContext.cubicCurveTo(controlX1, controlY1, controlX2, controlY2, anchorX, anchorY);
	}

	public function closePath():Void
	{
		activeDrawContext.closePath();
	}

	public function rect(x:Float, y:Float, width:Float, height:Float):Void
	{
		activeDrawContext.rect(x, y, width, height);
	}

	public function roundRect(x:Float, y:Float, width:Float, height:Float, ellipseWidth:Float, ellipseHeight:Float):Void
	{
		activeDrawContext.roundRect(x, y, width, height, Math.min(ellipseWidth, ellipseHeight) * 0.5);
	}

	public function roundRectComplex(x:Float, y:Float, width:Float, height:Float, topLeft:Float, topRight:Float, bottomRight:Float, bottomLeft:Float):Void
	{
		activeDrawContext.roundRectVarying(x, y, width, height, topLeft, topRight, bottomRight, bottomLeft);
	}

	public function circle(x:Float, y:Float, radius:Float):Void
	{
		activeDrawContext.circle(x, y, radius);
	}

	public function ellipse(x:Float, y:Float, width:Float, height:Float):Void
	{
		activeDrawContext.ellipse(x, y, width, height);
	}

	public function paintPath(hasFill:Bool, fillColor:Color, fillAlpha:Float, hasStroke:Bool, strokeThickness:Float, strokeColor:Color, strokeAlpha:Float,
			?fillGradient:CanvasGradient):Void
	{
		if (hasFill)
		{
			if (fillGradient != null)
			{
				if (fillGradient.isRadial)
				{
					activeDrawContext.fillRadialGradient(fillGradient.fromX, fillGradient.fromY, fillGradient.innerRadius, fillGradient.outerRadius,
						fillGradient.fromColor.red, fillGradient.fromColor.green, fillGradient.fromColor.blue,
						Std.int(Math.round(fillGradient.fromAlpha * 255.0)), fillGradient.toColor.red, fillGradient.toColor.green, fillGradient.toColor.blue,
						Std.int(Math.round(fillGradient.toAlpha * 255.0)));
				}
				else
				{
					activeDrawContext.fillLinearGradient(fillGradient.fromX, fillGradient.fromY, fillGradient.toX, fillGradient.toY,
						fillGradient.fromColor.red, fillGradient.fromColor.green, fillGradient.fromColor.blue,
						Std.int(Math.round(fillGradient.fromAlpha * 255.0)), fillGradient.toColor.red, fillGradient.toColor.green, fillGradient.toColor.blue,
						Std.int(Math.round(fillGradient.toAlpha * 255.0)));
				}
			}
			else
			{
				activeDrawContext.fillRGBA(fillColor.red, fillColor.green, fillColor.blue, Std.int(Math.round(fillAlpha * 255.0)));
			}

			activeDrawContext.fill();
		}

		if (hasStroke)
		{
			activeDrawContext.strokeWidth(strokeThickness);
			activeDrawContext.strokeRGBA(strokeColor.red, strokeColor.green, strokeColor.blue, Std.int(Math.round(strokeAlpha * 255.0)));
			activeDrawContext.stroke();
		}
	}

	private function ensureResources(windowId:Int):NanoVGSharedResources
	{
		if (!NanoVGNative.available()) return null;
		if (sharedResourcesByWindowId == null) sharedResourcesByWindowId = new IntMap();

		var resources = sharedResourcesByWindowId.get(windowId);
		if (resources != null && resources.handle != null && resources.drawContext != null)
		{
			return resources;
		}

		var handle = NanoVGNative.createGL3(NanoVGNative.ANTIALIAS | NanoVGNative.STENCIL_STROKES);
		if (handle == null) return null;

		resources = new NanoVGSharedResources(handle, NanoVGDrawContext.create(handle));
		sharedResourcesByWindowId.set(windowId, resources);
		return resources;
	}

	public static function invalidateSharedResources(?windowId:Int):Void
	{
		#if (cpp && windows)
		if (windowId != null && windowId >= 0)
		{
			releaseSharedResourcesForWindow(windowId);
		}
		else
		{
			releaseAllSharedResources();
		}
		#end
	}

	private static function reuseOrCreateTexture(runtime:gx.runtime.GraphaxeRuntime, bounds:Rectangle, pixelScale:Float, previous:CanvasSurface):RenderTexture
	{
		if (previous != null && Std.isOfType(previous.texture, RenderTexture))
		{
			var existing:RenderTexture = cast previous.texture;
			if (existing.width == bounds.width && existing.height == bounds.height && existing.scale == pixelScale)
			{
				return existing;
			}
		}

		return runtime.createRenderTexture(bounds.width, bounds.height, true, true, pixelScale);
	}

	#if (cpp && windows)
	private static function resolveResourceKey(runtime:gx.runtime.GraphaxeRuntime):Int
	{
		if (runtime != null && runtime.window != null && runtime.window.nativeWindow != null)
		{
			return runtime.window.nativeWindow.id;
		}

		// Managed child windows attach runtime.window after the runtime has already
		// built its root tree, so early canvas captures need to follow the active
		// host window instead of collapsing onto the shared fallback bucket.
		var currentWindow = Window.current;
		if (currentWindow != null && currentWindow.nativeWindow != null)
		{
			return currentWindow.nativeWindow.id;
		}

		return 0;
	}

	private static function captureGLState():NanoVGGLState
	{
		if (sharedGLState == null) sharedGLState = new NanoVGGLState();
		var state = sharedGLState;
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
		state.vertexArray = GLBindings.vertexArray();
		writeIntState(state.viewport, GL.getParameter(GL.VIEWPORT), 4);
		return state;
	}

	private static function restoreGLState(state:NanoVGGLState):Void
	{
		if (state == null) return;

		GL.useProgram(state.currentProgram);
		GL.bindFramebuffer(GL.FRAMEBUFFER, state.framebuffer);
		GL.bindVertexArray(state.vertexArray);
		GL.bindBuffer(GL.ARRAY_BUFFER, state.arrayBuffer);
		GL.bindBuffer(GL.ELEMENT_ARRAY_BUFFER, state.elementArrayBuffer);
		GL.activeTexture(state.activeTexture);
		GL.bindTexture(GL.TEXTURE_2D, state.texture2D);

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
	}

	private static function releaseAllSharedResources():Void
	{
		if (sharedResourcesByWindowId != null)
		{
			for (resources in sharedResourcesByWindowId)
			{
				if (resources != null && resources.handle != null)
				{
					NanoVGNative.delete(resources.handle);
				}
			}

			sharedResourcesByWindowId = null;
		}

		sharedGLState = null;
		NanoVGNative.resetTextureDrawer();
	}

	private static function releaseSharedResourcesForWindow(windowId:Int):Void
	{
		if (sharedResourcesByWindowId == null) return;

		var resources = sharedResourcesByWindowId.get(windowId);
		if (resources != null && resources.handle != null)
		{
			NanoVGNative.delete(resources.handle);
		}
		sharedResourcesByWindowId.remove(windowId);

		if (!hasSharedResources())
		{
			sharedResourcesByWindowId = null;
			sharedGLState = null;
			NanoVGNative.resetTextureDrawer();
		}
	}

	private static function hasSharedResources():Bool
	{
		if (sharedResourcesByWindowId == null) return false;
		for (_ in sharedResourcesByWindowId)
		{
			return true;
		}
		return false;
	}

	private static function writeIntState(target:Array<Int>, value:Dynamic, length:Int):Void
	{
		for (index in 0...length)
		{
			target[index] = Std.int(value[index]);
		}
	}

	private static function writeBoolState(target:Array<Bool>, value:Dynamic, length:Int):Void
	{
		for (index in 0...length)
		{
			target[index] = value[index];
		}
	}
	#end
}

private class NanoVGSharedResources
{
	public var drawContext:NanoVGDrawContext;
	public var handle:NanoVGHandle;

	public function new(handle:NanoVGHandle, drawContext:NanoVGDrawContext)
	{
		this.handle = handle;
		this.drawContext = drawContext;
	}
}

#if (cpp && windows)
private class NanoVGGLState
{
	public var activeTexture:Int = 0;
	public var arrayBuffer:GLBuffer;
	public var blendDstAlpha:Int = 0;
	public var blendDstRGB:Int = 0;
	public var blendEnabled:Bool = false;
	public var blendEquationAlpha:Int = 0;
	public var blendEquationRGB:Int = 0;
	public var blendSrcAlpha:Int = 0;
	public var blendSrcRGB:Int = 0;
	public var colorMask:Array<Bool> = [true, true, true, true];
	public var cullEnabled:Bool = false;
	public var currentProgram:GLProgram;
	public var depthEnabled:Bool = false;
	public var elementArrayBuffer:GLBuffer;
	public var framebuffer:GLFramebuffer;
	public var scissorBox:Array<Int> = [0, 0, 0, 0];
	public var scissorEnabled:Bool = false;
	public var stencilEnabled:Bool = false;
	public var texture2D:GLTexture;
	public var vertexArray:GLVertexArrayObject;
	public var viewport:Array<Int> = [0, 0, 0, 0];

	public function new() {}
}
#end
