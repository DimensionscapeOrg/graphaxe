package gx.display;

import gx.display._internal.GPUViewGLState;
import gx.errors.ArgumentError;
import gx.errors.StateError;
import gx.events.Event;
import gx.filters.FXAAFilter;
import gx.filters.FragmentFilter;
import gx.filters.SMAAFilter;
import gx.gpu.GPUBackend;
import gx.gpu.GPUContext;
import gx.math.Matrix;
import gx.rendering.AntialiasMode;
import gx.rendering.AntialiasModeTools;
import gx.rendering.RenderContext;
import gx.runtime.Viewport;
import gx.textures.RenderTexture;
import gx.textures.Texture;

/**
 * Display object that hosts custom GPU rendering.
 *
 * `RenderView` defaults to the legacy offscreen-texture behavior used by
 * `GPUView`, but can opt into a narrow direct-draw fast path through
 * {@link renderViewMode} when the renderer state is simple enough.
 */
class RenderView extends DisplayObject
{
	/** Whether the target should be cleared before each callback. */
	public var clear:Bool = true;
	/** Clear alpha used when {@link clear} is enabled. */
	public var clearAlpha:Float = 0.0;
	/** Clear color used when {@link clear} is enabled. */
	public var clearColor:Int = 0x000000;
	/** Whether the callback should run every frame instead of only when invalidated. */
	public var continuous(get, set):Bool;
	/** Optional Graphaxe-owned antialiasing applied only to this view. */
	public var antialiasMode(get, set):AntialiasMode;
	/** Callback that performs the custom GPU drawing. */
	public var renderCallback(get, set):GPUContext->Void;
	/** Opt into the cooperating-renderer contract in IGLManagedDrawContext.
	 * External callbacks default to queried GL snapshots. Changing the callback resets this flag.
	 */
	public var managedRenderState:Bool = false;
	/** Whether pointer hit testing should ignore this view and fall through to lower display layers. */
	public var hitTestPassthrough:Bool = false;
	/** Explicit pixel-resolution scale. Negative values use runtime content scale. */
	public var resolution:Float = -1.0;
	/** Requested rendering mode for this view. */
	public var renderViewMode(get, set):RenderViewMode;
	/** Resolved runtime preference for this view. */
	public var effectiveRenderViewMode(get, never):RenderViewMode;
	/** `true` when the active backend supports RenderView at all. */
	public var supported(get, never):Bool;
	/** `true` when the active backend can service direct-mode callbacks. */
	public var directSupported(get, never):Bool;
	/** Logical view height. */
	public var viewHeight(get, set):Float;
	/** Logical view width. */
	public var viewWidth(get, set):Float;

	private var dirty:Bool = true;
	private var surfaceContext:gx.rendering.ITextureGenerationContext;
	private var surfaceGeneration:Int = -1;
	private var aaPresentationImage:Image;
	private var aaPresentationTexture:RenderTexture;
	private var fxaaFilter:FXAAFilter;
	private var gpuContext:GPUContext;
	private var directViewport:Viewport = new Viewport();
	private var renderMatrix:Matrix = new Matrix();
	private var sourceTexture:RenderTexture;
	private var smaaFilter:SMAAFilter;
	private var syncScheduled:Bool = false;
	private var _antialiasMode:AntialiasMode = AntialiasMode.OFF;
	private var _continuous:Bool = false;
	private var _renderCallback:GPUContext->Void;
	private var _renderViewMode:RenderViewMode = RenderViewMode.OFFSCREEN;
	private var _viewHeight:Float;
	private var _viewWidth:Float;

	/**
	 * Creates a render host.
	 *
	 * @param viewWidth Logical view width.
	 * @param viewHeight Logical view height.
	 * @param renderCallback Optional draw callback.
	 */
	public function new(viewWidth:Float = 64.0, viewHeight:Float = 64.0, ?renderCallback:GPUContext->Void)
	{
		super();
		_renderKind = DisplayObject.KIND_RENDER_VIEW;
		gpuContext = new GPUContext();
		_viewWidth = viewWidth > 0.0 ? viewWidth : 0.0;
		_viewHeight = viewHeight > 0.0 ? viewHeight : 0.0;
		addEventListener(Event.ADDED_TO_STAGE, onAddedToStage);
		addEventListener(Event.REMOVED_FROM_STAGE, onRemovedFromStage);
		this.renderCallback = renderCallback;
	}

	/** Disposes the backing render texture and runtime hooks. */
	public override function dispose():Void
	{
		removeEventListener(Event.ADDED_TO_STAGE, onAddedToStage);
		removeEventListener(Event.REMOVED_FROM_STAGE, onRemovedFromStage);
		unscheduleSync();
		disposeTexture();
		if (fxaaFilter != null)
		{
			fxaaFilter.dispose();
			fxaaFilter = null;
		}
		if (smaaFilter != null)
		{
			smaaFilter.dispose();
			smaaFilter = null;
		}
		if (aaPresentationImage != null)
		{
			@:privateAccess aaPresentationImage.__setStage(null);
			aaPresentationImage.dispose();
			aaPresentationImage = null;
		}
		super.dispose();
	}

	/** Marks the view dirty so the callback will run again on the next sync. */
	public function invalidate():Void
	{
		dirty = true;
		invalidateRenderState();
		scheduleSync();
	}

	/**
	 * Renders the custom callback into the backing texture immediately.
	 *
	 * When {@link renderViewMode} prefers `DIRECT`, this still forces the safe
	 * offscreen path so callers can prepare a texture fallback explicitly.
	 *
	 * @throws StateError If the active backend does not support RenderView.
	 */
	public function sync():Void
	{
		syncOffscreen(false, false);
	}

	public override function getLocalBoundsWidth():Float
	{
		return _viewWidth;
	}

	public override function getLocalBoundsHeight():Float
	{
		return _viewHeight;
	}

	public override function hitTest(stageX:Float, stageY:Float):DisplayObject
	{
		if (hitTestPassthrough) return null;
		return super.hitTest(stageX, stageY);
	}

	@:dox(hide)
	@:noCompletion
	public override function __hitTestLocal(localX:Float, localY:Float):DisplayObject
	{
		if (hitTestPassthrough) return null;
		return super.__hitTestLocal(localX, localY);
	}

	@:dox(hide)
	@:allow(gx.rendering.Painter)
	private function __wantsDirectRender():Bool
	{
		return _renderViewMode != RenderViewMode.OFFSCREEN && !AntialiasModeTools.isEnabled(_antialiasMode);
	}

	@:dox(hide)
	@:allow(gx.rendering.Painter)
	private function __render(context:RenderContext, world:Matrix, worldAlpha:Float, ?viewport:Viewport):Void
	{
		checkSurfaceGeneration();
		if (viewport != null && __supportsDirectRender())
		{
			renderDirect(context, viewport);
			return;
		}

		if ((sourceTexture == null || dirty) && _renderCallback != null)
		{
			syncOffscreen(true, false);
		}
		var presentedTexture = getPresentedTexture();
		if (presentedTexture == null || _viewWidth <= 0.0 || _viewHeight <= 0.0) return;
		renderMatrix.copyFrom(world);
		context.drawTexturedQuad(renderMatrix, _viewWidth, _viewHeight, worldAlpha, __getRenderBlendMode(), presentedTexture);
	}

	private function syncOffscreen(force:Bool, deferUntilActiveFrame:Bool):Void
	{
		if (runtime == null || runtime.contextLost) return;
		checkSurfaceGeneration();
		if (((!dirty && !_continuous) && !force) || _renderCallback == null) return;

		if (runtime.getGPUBackend() == GPUBackend.UNKNOWN)
		{
			throw new StateError("RenderView is not supported by the active render backend.");
		}

		if (deferUntilActiveFrame && runtime.getGPUBackend() == GPUBackend.VULKAN && !runtime.__isRenderFrameActive())
		{
			return;
		}

		if (_viewWidth <= 0.0 || _viewHeight <= 0.0)
		{
			disposeTexture();
			dirty = false;
			if (!_continuous) unscheduleSync();
			return;
		}

		var pixelScale = resolvePixelScale();
		var pixelWidth = Std.int(Math.ceil(_viewWidth * pixelScale));
		var pixelHeight = Std.int(Math.ceil(_viewHeight * pixelScale));
		var mode = get_antialiasMode();
		var nextTexture = reuseOrCreateTexture(pixelScale, AntialiasModeTools.getMSAASamples(mode));
		var error:Dynamic = null;

		runtime.beginRenderTextureBundle(nextTexture, false, 0x000000, 0.0, true);
		var managedState = __usesManagedRenderState() ? runtime.getGLManagedDrawContext() : null;
		if (managedState != null) managedState.beginManagedDraw();
		var captureGLState = managedState == null && shouldCaptureGLState();
		var state = captureGLState ? GPUViewGLState.capture() : null;
		try
		{
			if (clear) runtime.clearCurrentRenderTarget(clearColor, clearAlpha, true, true);
			gpuContext.__configure(this, runtime, _viewWidth, _viewHeight, pixelWidth, pixelHeight, pixelScale, RenderViewMode.OFFSCREEN);
			_renderCallback(gpuContext);
		}
		catch (thrown:Dynamic)
		{
			error = thrown;
		}
		if (managedState != null) managedState.endManagedDraw();
		else if (captureGLState) GPUViewGLState.restore(state);
		runtime.endRenderTextureBundle(nextTexture);
		runtime.__finalizePendingRenderTextureBundle();
		if (managedState == null) runtime.invalidateRenderStateCache();

		sourceTexture = nextTexture;
		if (error == null)
		{
			refreshPresentationTexture(mode, pixelWidth, pixelHeight);
			surfaceContext = runtime.getTextureGenerationContext();
			surfaceGeneration = surfaceContext != null ? surfaceContext.getTextureGeneration() : -1;
		}
		else
		{
			disposePresentationTexture();
		}
		dirty = false;
		if (!_continuous) unscheduleSync();
		if (error != null) throw error;
	}

	private function renderDirect(context:RenderContext, viewport:Viewport):Void
	{
		if (_renderCallback == null || runtime == null) return;
		if (_viewWidth <= 0.0 || _viewHeight <= 0.0) return;
		if (runtime.getGPUBackend() == GPUBackend.UNKNOWN)
		{
			throw new StateError("RenderView direct mode is not supported by the active render backend.");
		}

		var pixelWidth = viewport != null ? viewport.width : 0;
		var pixelHeight = viewport != null ? viewport.height : 0;
		var pixelScaleX = _viewWidth > 0.0 ? pixelWidth / _viewWidth : 1.0;
		var pixelScaleY = _viewHeight > 0.0 ? pixelHeight / _viewHeight : 1.0;
		var pixelScale = pixelScaleX > 0.0 ? pixelScaleX : (pixelScaleY > 0.0 ? pixelScaleY : 1.0);
		var error:Dynamic = null;

		directViewport.copyFrom(viewport);
		context.beginExternalDraw(directViewport, true);
		var managedState = __usesManagedRenderState() ? runtime.getGLManagedDrawContext() : null;
		if (managedState != null) managedState.beginManagedDraw();
		var captureGLState = managedState == null && shouldCaptureGLState();
		var state = captureGLState ? GPUViewGLState.capture() : null;
		try
		{
			if (clear) runtime.clearCurrentRenderTarget(clearColor, clearAlpha, true, true);
			gpuContext.__configure(this, runtime, _viewWidth, _viewHeight, pixelWidth, pixelHeight, pixelScale, RenderViewMode.DIRECT);
			_renderCallback(gpuContext);
		}
		catch (thrown:Dynamic)
		{
			error = thrown;
		}
		if (managedState != null) managedState.endManagedDraw();
		else if (captureGLState) GPUViewGLState.restore(state);
		context.endExternalDraw(true);
		dirty = false;
		if (!_continuous) unscheduleSync();
		if (error != null) throw error;
	}

	private function checkSurfaceGeneration():Void {
		if (runtime == null || runtime.contextLost) return;
		var context = runtime.getTextureGenerationContext();
		if (context != surfaceContext || (context != null && context.getTextureGeneration() != surfaceGeneration)) dirty = true;
	}

	private function onAddedToStage(_):Void
	{
		scheduleSync();
	}

	private function onRemovedFromStage(_):Void
	{
		unscheduleSync();
	}

	private function onSyncRender(_):Void
	{
		if (__wantsDirectRender())
		{
			if (_continuous) invalidateRenderState();
		}
		else
		{
			syncOffscreen(false, true);
		}
	}

	private function resolvePixelScale():Float
	{
		if (resolution > 0.0) return resolution;
		if (runtime != null && runtime.config != null && runtime.config.contentScaleFactor > 0.0) return runtime.config.contentScaleFactor;
		return 1.0;
	}

	private function reuseOrCreateTexture(pixelScale:Float, sampleCount:Int):RenderTexture
	{
		if (sourceTexture != null
			&& sourceTexture.runtime == runtime
			&& sourceTexture.width == _viewWidth
			&& sourceTexture.height == _viewHeight
			&& sourceTexture.scale == pixelScale
			&& sourceTexture.renderTarget != null
			&& sourceTexture.renderTarget.sampleCount == (sampleCount > 1 ? sampleCount : 1))
		{
			return sourceTexture;
		}

		disposeSourceTexture();
		return runtime.createRenderTexture(_viewWidth, _viewHeight, true, true, pixelScale, sampleCount);
	}

	private function disposeTexture():Void
	{
		surfaceContext = null;surfaceGeneration = -1;
		disposePresentationTexture();
		disposeSourceTexture();
	}

	private function disposeSourceTexture():Void
	{
		if (sourceTexture != null)
		{
			sourceTexture.dispose();
			sourceTexture = null;
		}
	}

	private function disposePresentationTexture():Void
	{
		if (aaPresentationTexture != null)
		{
			aaPresentationTexture.dispose();
			aaPresentationTexture = null;
		}
	}

	private function scheduleSync():Void
	{
		if (stage == null || syncScheduled || _renderCallback == null) return;
		syncScheduled = true;
		addEventListener(Event.RENDER, onSyncRender);
	}

	private function unscheduleSync():Void
	{
		if (!syncScheduled) return;
		syncScheduled = false;
		removeEventListener(Event.RENDER, onSyncRender);
	}

	private function __supportsDirectRender():Bool
	{
		return directSupported && __wantsDirectRender();
	}

	private function shouldCaptureGLState():Bool
	{
		var backend = runtime != null ? runtime.getGPUBackend() : GPUBackend.UNKNOWN;
		return backend == GPUBackend.OPENGL || backend == GPUBackend.WEBGL;
	}
	/** Subclasses can further restrict the opt-in to their known callback and renderer. */
	@:dox(hide)
	public function __usesManagedRenderState():Bool return managedRenderState;

	private function get_continuous():Bool
	{
		return _continuous;
	}

	private function set_continuous(value:Bool):Bool
	{
		if (_continuous == value) return value;
		_continuous = value;
		if (_continuous) scheduleSync();
		else if (!dirty) unscheduleSync();
		return value;
	}

	private function get_renderCallback():GPUContext->Void
	{
		return _renderCallback;
	}

	private function set_renderCallback(value:GPUContext->Void):GPUContext->Void
	{
		if (Reflect.compareMethods(_renderCallback, value)) return value;
		managedRenderState = false;
		_renderCallback = value;
		if (_renderCallback == null)
		{
			disposeTexture();
			dirty = false;
			unscheduleSync();
		}
		else
		{
			invalidate();
		}
		return value;
	}

	private inline function get_antialiasMode():AntialiasMode
	{
		return _antialiasMode;
	}

	private function set_antialiasMode(value:AntialiasMode):AntialiasMode
	{
		var resolved = AntialiasModeTools.sanitize(value);
		if (AntialiasModeTools.equals(_antialiasMode, resolved)) return _antialiasMode;
		_antialiasMode = resolved;
		if (!requiresPostProcessAntialias(_antialiasMode))
		{
			disposePresentationTexture();
		}
		invalidate();
		return _antialiasMode;
	}

	private function get_renderViewMode():RenderViewMode
	{
		return _renderViewMode;
	}

	private function set_renderViewMode(value:RenderViewMode):RenderViewMode
	{
		var resolved = value != null ? value : RenderViewMode.OFFSCREEN;
		if (!RenderViewMode.isValid(resolved))
		{
			throw new ArgumentError("Invalid RenderViewMode: " + value);
		}

		if (_renderViewMode == resolved) return resolved;
		_renderViewMode = resolved;
		invalidate();
		return resolved;
	}

	private function get_effectiveRenderViewMode():RenderViewMode
	{
		if (_renderViewMode == RenderViewMode.OFFSCREEN || AntialiasModeTools.isEnabled(_antialiasMode)) return RenderViewMode.OFFSCREEN;
		return directSupported ? RenderViewMode.DIRECT : RenderViewMode.OFFSCREEN;
	}

	private function get_supported():Bool
	{
		return runtime != null && runtime.getGPUBackend() != GPUBackend.UNKNOWN;
	}

	private function get_directSupported():Bool
	{
		return supported;
	}

	private function get_viewWidth():Float
	{
		return _viewWidth;
	}

	private function set_viewWidth(value:Float):Float
	{
		value = value > 0.0 ? value : 0.0;
		if (_viewWidth == value) return value;
		_viewWidth = value;
		invalidate();
		return value;
	}

	private function get_viewHeight():Float
	{
		return _viewHeight;
	}

	private function set_viewHeight(value:Float):Float
	{
		value = value > 0.0 ? value : 0.0;
		if (_viewHeight == value) return value;
		_viewHeight = value;
		invalidate();
		return value;
	}

	private function refreshPresentationTexture(mode:AntialiasMode, pixelWidth:Int, pixelHeight:Int):Void
	{
		if (!requiresPostProcessAntialias(mode))
		{
			disposePresentationTexture();
			return;
		}
		if (runtime == null || sourceTexture == null || pixelWidth <= 0 || pixelHeight <= 0)
		{
			disposePresentationTexture();
			return;
		}

		var runtimeScale = resolveRuntimeScale();
		var logicalWidth = pixelWidth / runtimeScale;
		var logicalHeight = pixelHeight / runtimeScale;
		var nextTexture = reuseOrCreatePresentationTexture(logicalWidth, logicalHeight, runtimeScale);
		if (nextTexture == null)
		{
			disposePresentationTexture();
			return;
		}

		var filter = resolvePresentationFilter(mode);
		if (filter == null)
		{
			disposePresentationTexture();
			return;
		}

		var image = ensurePresentationImage();
		image.texture = sourceTexture;
		image.width = logicalWidth;
		image.height = logicalHeight;
		image.filter = filter;
		@:privateAccess image.__setStage(stage);
		try
		{
			runtime.renderToTextureInline(nextTexture, image, null, 1.0, true, 0x000000, 0.0);
		}
		catch (error:Dynamic)
		{
			image.filter = null;
			@:privateAccess image.__setStage(null);
			throw error;
		}
		image.filter = null;
		@:privateAccess image.__setStage(null);
		aaPresentationTexture = nextTexture;
	}

	private function reuseOrCreatePresentationTexture(logicalWidth:Float, logicalHeight:Float, scale:Float):RenderTexture
	{
		if (runtime == null || logicalWidth <= 0.0 || logicalHeight <= 0.0) return null;

		var nativeWidth = Std.int(Math.max(1, Math.ceil(logicalWidth * scale)));
		var nativeHeight = Std.int(Math.max(1, Math.ceil(logicalHeight * scale)));
		if (aaPresentationTexture != null
			&& aaPresentationTexture.runtime == runtime
			&& aaPresentationTexture.scale == scale
			&& aaPresentationTexture.data != null
			&& aaPresentationTexture.data.width == nativeWidth
			&& aaPresentationTexture.data.height == nativeHeight
			&& aaPresentationTexture.renderTarget != null
			&& aaPresentationTexture.renderTarget.sampleCount == 1)
		{
			return aaPresentationTexture;
		}

		disposePresentationTexture();
		return runtime.createRenderTexture(logicalWidth, logicalHeight, true, false, scale, 1);
	}

	private function resolvePresentationFilter(mode:AntialiasMode):FragmentFilter
	{
		return switch (mode)
		{
			case AntialiasMode.FXAA(_):
				var filter = ensureFXAAFilter();
				filter.quality = AntialiasModeTools.getFXAAQuality(mode);
				filter;
			case AntialiasMode.SMAA(_):
				var filter = ensureSMAAFilter();
				filter.quality = AntialiasModeTools.getSMAAQuality(mode);
				filter;
			default:
				null;
		};
	}

	private function ensureFXAAFilter():FXAAFilter
	{
		if (fxaaFilter == null) fxaaFilter = new FXAAFilter();
		return fxaaFilter;
	}

	private function ensureSMAAFilter():SMAAFilter
	{
		if (smaaFilter == null) smaaFilter = new SMAAFilter();
		return smaaFilter;
	}

	private function ensurePresentationImage():Image
	{
		if (aaPresentationImage == null) aaPresentationImage = new Image(Texture.sharedWhitePixel());
		return aaPresentationImage;
	}

	private inline function getPresentedTexture():Texture
	{
		return aaPresentationTexture != null ? aaPresentationTexture : sourceTexture;
	}

	private inline function requiresPostProcessAntialias(mode:AntialiasMode):Bool
	{
		return switch (mode)
		{
			case AntialiasMode.FXAA(_), AntialiasMode.SMAA(_):
				true;
			default:
				false;
		};
	}

	private inline function resolveRuntimeScale():Float
	{
		if (runtime != null && runtime.config != null && runtime.config.contentScaleFactor > 0.0)
		{
			return runtime.config.contentScaleFactor;
		}
		return 1.0;
	}
}
