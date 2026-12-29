package gx.display._internal;

import haxe.ds.ObjectMap;
import gx._internal.lime.rendering.GLRenderContext;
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
import gx.textures.RenderTexture;
import gx.display.CanvasGradient;
import gx.display.CanvasBitmapPaint;
import gx.display.BitmapData;
import haxe.io.Bytes;
import lime.graphics.Image;
import lime.graphics.ImageBuffer;
import lime.graphics.PixelFormat;
import lime.utils.UInt8Array;
import gx.utils.Color;

@:dox(hide)
class NanoVGCanvasRenderer implements CanvasRenderer implements CanvasCommandSink
{
	private static var sharedResourcesByContext:ObjectMap<GLRenderContext, NanoVGSharedResources>;
	private var activeDrawContext:NanoVGDrawContext;
	private final singleImages = new CanvasBitmapImages();
	private final tileImages = new CanvasBitmapImages();
	private final gradientRamps = new NanoVGGradientRamps();
	#if (cpp && windows)
	private static var sharedGLState:NanoVGGLState;
	#end

	public function new()
	{
	}

	public function dispose():Void
	{
		// Shared GPU resources belong to the device, not the last Canvas instance.
		activeDrawContext = null;
		singleImages.pixels.clear();
		tileImages.pixels.clear();
		gradientRamps.clear();
	}

	public function render(canvas:Canvas, commands:Array<CanvasCommand>, bounds:Rectangle, pixelScale:Float, previous:CanvasSurface):CanvasSurface
	{
		#if !(cpp && windows)
		return null;
		#else
		var runtime = canvas.resolveActiveRuntime();
		if (runtime == null) return null;
		if (runtime.getGPUBackend() != GPUBackend.OPENGL) return null;

		var context:GLRenderContext = cast runtime.getTextureGenerationContext();
		if (context == null) return null;
		var resources = ensureResources(context);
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
		singleImages.finishFrame(resources.drawContext);
		tileImages.finishFrame(resources.drawContext);
		gradientRamps.finishFrame(resources.drawContext);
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

	public function markPathHole():Void
	{
		activeDrawContext.markPathHole();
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
			?fillGradient:CanvasGradient, ?bitmapPaint:CanvasBitmapPaint):Void
	{
		if (hasFill && bitmapPaint != null)
		{
			paintBitmap(bitmapPaint);
		}
		else if (hasFill)
		{
			var transform = fillGradient == null ? null : fillGradient.paintTransform;
			if (transform != null)
			{
				activeDrawContext.save();
				activeDrawContext.transform(transform.a, transform.b, transform.c, transform.d, transform.tx, transform.ty);
			}
			if (fillGradient != null)
			{
				if (fillGradient.interior.length > 0)
				{
					if (!gradientRamps.apply(activeDrawContext, fillGradient))
					{
						activeDrawContext.fillRGBA(fillGradient.toColor.red, fillGradient.toColor.green, fillGradient.toColor.blue,
							Math.round(fillGradient.toAlpha * 255.0));
					}
				}
				else if (fillGradient.isRadial)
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
			if (transform != null) activeDrawContext.restore();
		}

		if (hasStroke)
		{
			activeDrawContext.strokeWidth(strokeThickness);
			activeDrawContext.strokeRGBA(strokeColor.red, strokeColor.green, strokeColor.blue, Std.int(Math.round(strokeAlpha * 255.0)));
			activeDrawContext.stroke();
		}
	}

	private function paintBitmap(paint:CanvasBitmapPaint):Void
	{
		var bitmap = paint.bitmap;
		if (bitmap.width <= 0 || bitmap.height <= 0 || bitmap.image == null) return;
		var cache = paint.repeat ? tileImages : singleImages;
		var border = paint.repeat ? 0 : 1;
		var image = cache.frame.get(bitmap);
		var width = bitmap.width + 2 * border, height = bitmap.height + 2 * border;
		if (image == null)
		{
			var prepared = cache.pixels.get(bitmap);
			if (prepared == null || prepared.source != bitmap.image || prepared.version != bitmap.image.version)
			{
				// Transparent padding prevents edge clamping. Premultiply before
				// filtering so transparent texels cannot introduce a dark fringe.
				var source = bitmap.getPixels(bitmap.rect);
				if (source == null) return;
				var rgba = source;
				if (border != 0)
				{
					rgba = Bytes.alloc(width * height * 4);
					for (row in 0...bitmap.height)
					{
						rgba.blit(((row + 1) * width + 1) * 4, source, row * bitmap.width * 4, bitmap.width * 4);
					}
				}
				var pixels = new Image(new ImageBuffer(UInt8Array.fromBytes(rgba), width, height, 32, PixelFormat.RGBA32));
				pixels.premultiplied = true;
				prepared = {source: bitmap.image, version: bitmap.image.version, data: pixels.data.toBytes()};
				cache.pixels.set(bitmap, prepared);
			}
			image = activeDrawContext.createImageRGBA(width, height, prepared.data, paint.repeat);
			if (image <= 0) return;
			cache.frame.set(bitmap, image);
		}
		var matrix = paint.transform.clone();
		matrix.tx -= border * (matrix.a + matrix.c);
		matrix.ty -= border * (matrix.b + matrix.d);
		activeDrawContext.fillImagePaint(image, width, height, matrix, paint.alpha);
		activeDrawContext.fill();
	}

	private function ensureResources(context:GLRenderContext):NanoVGSharedResources
	{
		if (!NanoVGNative.available()) return null;
		if (sharedResourcesByContext == null) sharedResourcesByContext = new ObjectMap();

		var resources = sharedResourcesByContext.get(context);
		if (resources != null && resources.handle != null && resources.drawContext != null)
		{
			return resources;
		}

		var handle = NanoVGNative.createGL3(NanoVGNative.ANTIALIAS | NanoVGNative.STENCIL_STROKES);
		if (handle == null) return null;

		resources = new NanoVGSharedResources(NanoVGDrawContext.create(handle));
		resources.handle = handle;
		sharedResourcesByContext.set(context, resources);
		return resources;
	}

	public static function invalidateSharedResources(context:GLRenderContext):Void
	{
		#if (cpp && windows)
		releaseSharedResources(context, false);
		#end
	}

	/** Discards a lost namespace without GL calls or changing the current window. */
	public static function abandonSharedResources(context:GLRenderContext):Void
	{
		#if (cpp && windows)
		releaseSharedResources(context, true);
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

	private static function releaseSharedResources(context:GLRenderContext, abandon:Bool):Void
	{
		if (sharedResourcesByContext == null || context == null) return;

		var resources = sharedResourcesByContext.get(context);
		if (resources != null && resources.handle != null)
		{
			if (abandon) NanoVGNative.abandon(resources.handle);
			else NanoVGNative.delete(resources.handle);
			resources.handle = null;
			resources.drawContext = null;
		}
		sharedResourcesByContext.remove(context);
		sharedGLState = null;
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

private class CanvasBitmapImages
{
	public final frame:ObjectMap<BitmapData, Int> = new ObjectMap();
	public final pixels:ObjectMap<BitmapData, {source:Image, version:Int, data:Bytes}> = new ObjectMap();

	public function new() {}

	public function finishFrame(context:NanoVGDrawContext):Void
	{
		for (image in frame) context.deleteImage(image);
		for (bitmap in pixels.keys()) if (!frame.exists(bitmap)) pixels.remove(bitmap);
		frame.clear();
	}
}

private class NanoVGSharedResources
{
	public var drawContext:NanoVGDrawContext;
	/** Not an argument of `new`: hxcpp 4.3 doesn't compile a class that is made with a raw pointer. **/
	public var handle:NanoVGHandle;

	public function new(drawContext:NanoVGDrawContext)
	{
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
