package gx.display;

import gx.display._internal.CairoCanvasRenderer;
import gx.display._internal.CanvasRenderer;
import gx.display._internal.CanvasSurface;
import gx.display._internal.NanoVGCanvasRenderer;
import gx.display._internal.WebCanvasRenderer;
import gx.display.BitmapData;
import gx.errors.StateError;
import gx.events.Event;
import gx.events.ResizeEvent;
import gx.math.Matrix;
import gx.math.Rectangle;
import gx.runtime.GraphaxeRuntime;
import gx.rendering.BatchEndReason;
import gx.rendering.BatchProcessor;
import gx.rendering.Projection3D;
import gx.rendering.RenderContext;

/**
 * Immediate-mode 2D drawing surface rendered into a texture-backed display object.
 */
class Canvas extends DisplayObject
{
	/** Drawing command builder for this canvas. */
	public var graphics(default, null):CanvasGraphics;
	/** Explicit canvas pixel resolution scale. Negative values use runtime content scale. */
	public var resolution(default, set):Float = -1.0;
	/** Multiplier for the raster scale, useful when zooming the canvas. */
	public var resolutionScale(default, set):Float = 1.0;
	/** Fixed local rectangle to rasterize. Null fits the texture to the drawing commands. */
	public var rasterBounds(get, set):Rectangle;
	/** `true` when the active backend can render this canvas type. */
	public var supported(get, never):Bool;

	private var boundsHelper:Rectangle = new Rectangle();
	private var dirty:Bool = true;
	private var fallbackRenderer:CanvasRenderer;
	private var primaryRenderer:CanvasRenderer;
	private var renderBounds:Rectangle = new Rectangle();
	private var renderMatrix:Matrix = new Matrix();
	private var surface:CanvasSurface;
	private var surfaceContext:gx.rendering.ITextureGenerationContext;
	private var surfaceGeneration:Int = -1;
	/** The stage that paints it before the next frame, or null when it is painted. */
	private var paintedBy:Stage;
	private var scaleStage:Stage;
	private var rasterScale:Float = 0.0;
	private var fixedRasterBounds:Rectangle;
	private var rasterPixelOffsetX:Float = 0.0;
	private var rasterPixelOffsetY:Float = 0.0;

	/** Creates an empty canvas. */
	public function new()
	{
		super();
		_renderKind = DisplayObject.KIND_CANVAS;
		graphics = new CanvasGraphics(onGraphicsChanged);
		primaryRenderer = createPrimaryRenderer();
		fallbackRenderer = createFallbackRenderer();
		addEventListener(Event.ADDED_TO_STAGE, onAddedToStage);
		addEventListener(Event.REMOVED_FROM_STAGE, onRemovedFromStage);
	}

	/** Disposes renderer resources and the current canvas surface. */
	public override function dispose():Void
	{
		removeEventListener(Event.ADDED_TO_STAGE, onAddedToStage);
		removeEventListener(Event.REMOVED_FROM_STAGE, onRemovedFromStage);
		onRemovedFromStage(null);
		if (surface != null)
		{
			surface.dispose();
			surface = null;
		}
		surfaceContext = null;
		surfaceGeneration = -1;
		var previousPrimary = primaryRenderer;
		if (primaryRenderer != null)
		{
			primaryRenderer.dispose();
			primaryRenderer = null;
		}
		if (fallbackRenderer != null)
		{
			if (fallbackRenderer != previousPrimary) fallbackRenderer.dispose();
			fallbackRenderer = null;
		}
		super.dispose();
	}

	/**
	 * Rebuilds the canvas texture immediately when its command list is dirty.
	 *
	 * @throws StateError If no supported canvas backend can create a surface.
	 */
	public function sync():Void
	{
		var activeRuntime = resolveActiveRuntime();
		if (activeRuntime != null && activeRuntime.contextLost) return;
		if (surfaceGenerationChanged()) dirty = true;
		var pixelScale = resolvePixelScale();
		if (!dirty && pixelScale == rasterScale)
		{
			unscheduleSync();
			return;
		}
		var nextBounds = graphics.copyBounds(boundsHelper);
		if (fixedRasterBounds != null && nextBounds.width > 0.0 && nextBounds.height > 0.0)
		{
			nextBounds.copyFrom(fixedRasterBounds);
		}
		snapBoundsToPixels(nextBounds, pixelScale, rasterPixelOffsetX, rasterPixelOffsetY);
		if (nextBounds.width <= 0.0 || nextBounds.height <= 0.0)
		{
			dirty = false;
			rasterScale = pixelScale;
			renderBounds.setTo(0.0, 0.0, 0.0, 0.0);
			if (surface != null)
			{
				surface.dispose();
				surface = null;
			}
			unscheduleSync();
			return;
		}

		var renderer = resolveRenderer();
		if (renderer == null)
		{
			throw new StateError("Canvas is not supported by the active render backend.");
		}
		var nextSurface:CanvasSurface = null;
		try
		{
			nextSurface = renderer != null ? renderer.render(this, graphics.__getCommandsUnsafe(), nextBounds, pixelScale, surface) : null;
		}
		catch (error:Dynamic)
		{
			var rendererClass = renderer != null ? Type.getClass(renderer) : null;
			var rendererName = rendererClass != null ? Type.getClassName(rendererClass) : "unknown";
			var canvasLabel = name != null && name.length > 0 ? name : "unnamed-canvas";
			throw new StateError(
				"Canvas render failed via " + rendererName
				+ " for " + canvasLabel
				+ " bounds=" + nextBounds.width + "x" + nextBounds.height
				+ " at (" + nextBounds.x + ", " + nextBounds.y + ")"
				+ " pixelScale=" + pixelScale
				+ ": " + Std.string(error)
			);
		}
		if (nextSurface == null && fallbackRenderer != null && fallbackRenderer != renderer)
		{
			if (surface != null)
			{
				surface.dispose();
				surface = null;
			}

			nextSurface = fallbackRenderer.render(this, graphics.__getCommandsUnsafe(), nextBounds, pixelScale, null);
		}

		if (nextSurface != surface)
		{
			if (surface != null) surface.dispose();
			surface = nextSurface;
		}

		if (surface == null)
		{
			throw new StateError("Canvas could not create a surface for the active render backend.");
		}

		renderBounds.copyFrom(nextBounds);
		surfaceContext = activeRuntime != null ? activeRuntime.getTextureGenerationContext() : null;
		surfaceGeneration = surfaceContext != null ? surfaceContext.getTextureGeneration() : -1;
		rasterScale = pixelScale;
		dirty = false;

		unscheduleSync();
	}

	public override function getLocalBounds(?out:Rectangle):Rectangle
	{
		if (fixedRasterBounds != null) return out == null ? fixedRasterBounds.clone() : out.copyFrom(fixedRasterBounds);
		return graphics.copyBounds(out);
	}

	public override function getLocalBoundsWidth():Float
	{
		return getLocalBounds(boundsHelper).width;
	}

	public override function getLocalBoundsHeight():Float
	{
		return getLocalBounds(boundsHelper).height;
	}

	@:dox(hide)
	@:allow(gx.rendering.Painter)
	private function __enqueue(processor:BatchProcessor, context:RenderContext, world:Matrix, worldAlpha:Float, ?projection:Projection3D):Void
	{
		if (surfaceGenerationChanged())
		{
			// Replay only at the generation boundary; ordinary Canvas draws remain
			// batched. Flush pending geometry before opening its offscreen target.
			if (processor != null) processor.finish(context, BatchEndReason.CANVAS);
			sync();
		}
		if (surface == null || surface.texture == null || renderBounds.width <= 0.0 || renderBounds.height <= 0.0 || processor == null) return;
		renderMatrix.copyFrom(world);
		renderMatrix.translate(renderBounds.x, renderBounds.y);
		if (projection != null)
		{
			processor.addTexturedQuadProjected(surface.texture, renderMatrix, projection, renderBounds.width, renderBounds.height, worldAlpha, __getRenderBlendMode(),
				context);
		}
		else
		{
			processor.addTexturedQuad(surface.texture, renderMatrix, renderBounds.width, renderBounds.height, worldAlpha, __getRenderBlendMode(), context);
		}
	}

	@:dox(hide)
	@:allow(gx.rendering.Painter)
	private function __render(context:RenderContext, world:Matrix, worldAlpha:Float):Void
	{
		if (surfaceGenerationChanged()) sync();
		if (surface == null || surface.texture == null || renderBounds.width <= 0.0 || renderBounds.height <= 0.0) return;
		renderMatrix.copyFrom(world);
		renderMatrix.translate(renderBounds.x, renderBounds.y);
		context.drawTexturedQuad(renderMatrix, renderBounds.width, renderBounds.height, worldAlpha, __getRenderBlendMode(), surface.texture);
	}

	@:dox(hide)
	@:allow(gx.ui._internal.ThemeTextureCache)
	private function __captureDirectTexture():gx.textures.Texture
	{
		sync();
		if (surface == null || surface.texture == null || surface.bitmapData != null) return null;
		return surface.texture;
	}

	@:dox(hide)
	@:allow(gx.ui._internal.ThemeTextureCache)
	private function __captureBitmapData():BitmapData
	{
		sync();
		if (surface == null) return null;
		if (surface.bitmapData != null) return surface.bitmapData.clone();
		if (surface.texture != null) return surface.texture.toBitmapData();
		return null;
	}

	private function onGraphicsChanged():Void
	{
		dirty = true;
		invalidateRenderState();
		scheduleSync();
	}

	private function surfaceGenerationChanged():Bool
	{
		if (surface == null || surface.texture == null) return false;
		var activeRuntime = resolveActiveRuntime();
		if (activeRuntime == null || activeRuntime.contextLost) return false;
		var context = activeRuntime.getTextureGenerationContext();
		return context != surfaceContext || (context != null && context.getTextureGeneration() != surfaceGeneration);
	}

	private function onAddedToStage(_):Void
	{
		scaleStage = stage;
		scaleStage.addEventListener(ResizeEvent.RESIZE, onStageResize);
		scheduleSync();
	}

	private function onRemovedFromStage(_):Void
	{
		if (scaleStage != null) scaleStage.removeEventListener(ResizeEvent.RESIZE, onStageResize);
		scaleStage = null;
		unscheduleSync();
	}

	private function onStageResize(_:ResizeEvent):Void
	{
		if (rasterScale != resolvePixelScale()) onGraphicsChanged();
	}

	private function scheduleSync():Void
	{
		if (stage == null || paintedBy != null) return;
		paintedBy = stage;
		paintedBy.__addUnpainted(this);
	}

	private function unscheduleSync():Void
	{
		if (paintedBy == null) return;
		paintedBy.__removeUnpainted(this);
		paintedBy = null;
	}

	private function resolvePixelScale():Float
	{
		if (resolution > 0.0) return resolution * resolutionScale;
		var activeRuntime = resolveActiveRuntime();
		if (activeRuntime != null && activeRuntime.config != null && activeRuntime.config.contentScaleFactor > 0.0)
		{
			return activeRuntime.config.contentScaleFactor * resolutionScale;
		}
		return resolutionScale;
	}

	private function set_resolution(value:Float):Float
	{
		if (value == resolution) return value;
		resolution = value;
		onGraphicsChanged();
		return value;
	}

	private function set_resolutionScale(value:Float):Float
	{
		if (value <= 0.0 || !Math.isFinite(value) || value == resolutionScale) return resolutionScale;
		resolutionScale = value;
		onGraphicsChanged();
		return value;
	}

	private function get_rasterBounds():Rectangle
	{
		return fixedRasterBounds == null ? null : fixedRasterBounds.clone();
	}

	private function set_rasterBounds(value:Rectangle):Rectangle
	{
		if (fixedRasterBounds == null ? value == null : fixedRasterBounds.equals(value)) return value;
		fixedRasterBounds = value == null ? null : value.clone();
		onGraphicsChanged();
		return value;
	}

	/** Aligns the cached texture grid to a translated target. Offsets are in raster pixels along the local axes. */
	public function setRasterPixelOffset(x:Float = 0.0, y:Float = 0.0):Void
	{
		if (!Math.isFinite(x) || !Math.isFinite(y)) throw new StateError("Canvas raster offsets must be finite.");
		x -= Math.floor(x);
		y -= Math.floor(y);
		if (x == rasterPixelOffsetX && y == rasterPixelOffsetY) return;
		rasterPixelOffsetX = x;
		rasterPixelOffsetY = y;
		onGraphicsChanged();
	}

	private static function snapBoundsToPixels(bounds:Rectangle, pixelScale:Float, x:Float, y:Float):Void
	{
		if (bounds == null || pixelScale <= 0.0 || bounds.width <= 0.0 || bounds.height <= 0.0) return;
		var left = Math.floor(bounds.x * pixelScale + x);
		var top = Math.floor(bounds.y * pixelScale + y);
		var right = Math.ceil(bounds.right * pixelScale + x);
		var bottom = Math.ceil(bounds.bottom * pixelScale + y);
		bounds.setTo((left - x) / pixelScale, (top - y) / pixelScale, (right - left) / pixelScale, (bottom - top) / pixelScale);
	}

	private function resolveRenderer():CanvasRenderer
	{
		return primaryRenderer != null ? primaryRenderer : fallbackRenderer;
	}

	@:dox(hide)
	@:allow(gx.display._internal.NanoVGCanvasRenderer)
	private inline function resolveActiveRuntime():GraphaxeRuntime
	{
		return runtime != null ? runtime : GraphaxeRuntime.current;
	}

	private function get_supported():Bool
	{
		return resolveRenderer() != null;
	}

	/**
		The backend this canvas draws through.

		Chosen by target, with one override: `-Dgx_canvas_cairo` forces the
		Cairo path on a build that would otherwise take NanoVG. Cairo is
		already the native fallback, so this changes which one is exercised
		rather than reaching for anything new -- it exists so the two can be
		rendered side by side and compared, which is the only way a claim
		that they agree can be checked rather than assumed.
	**/
	private static function createPrimaryRenderer():CanvasRenderer
	{
		#if (cpp && windows && !gx_canvas_cairo)
		return new NanoVGCanvasRenderer();
		#elseif (js && html5)
		return new WebCanvasRenderer();
		#elseif lime_cairo
		return new CairoCanvasRenderer();
		#else
		return null;
		#end
	}

	private static function createFallbackRenderer():CanvasRenderer
	{
		#if (cpp || hl)
		#if lime_cairo
		return new CairoCanvasRenderer();
		#else
		return null;
		#end
		#else
		return null;
		#end
	}
}
