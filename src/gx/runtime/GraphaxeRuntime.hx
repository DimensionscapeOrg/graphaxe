package gx.runtime;

import gx.GraphaxeConfig;
import gx.audio.AudioEngine;
import gx.motion.Juggler;
import gx.motion.scheduler.Scheduler;
import gx.motion.scheduler.TimeDomainRegistry;
import gx.assets.AssetCatalog;
import gx.assets.AssetManager;
import gx.assets.IAssetBackend;
import gx.assets.PackedTextureVariantFamily;
import gx.display.BlendMode;
import gx.display.DisplayObject;
import gx.display.DisplayObjectContainer;
import gx.display.IFocusable;
import gx.display.Image;
import gx.display.Stage;
import gx.errors.StateError;
import gx.errors.GraphaxeError;
import gx.events.Event;
import gx.events.EventDispatcher;
import gx.events.KeyboardEvent;
import gx.events.MouseEvent;
import gx.events.PointerDeviceType;
import gx.events.PointerPhase;
import gx.events.PointerProcessor;
import gx.events.MouseWheelDeltaMode;
import gx.events.ResizeEvent;
import gx.events.TouchProcessor;
import gx.events.UncaughtErrorEvent;
import gx.events.UncaughtErrorPhase;
#if telemetry
import gx.telemetry.RuntimeTelemetry;
import gx.runtime._internal.GraphaxeRuntimeTelemetryHooks;
#end
import gx.filters.FXAAFilter;
import gx.filters.FragmentFilter;
import gx.filters.SMAAFilter;
import gx.gpu.GPUBackend;
import gx.math.Matrix;
import gx.math.Rectangle;
import gx.rendering.AntialiasMode;
import gx.rendering.AntialiasModeTools;
import gx.rendering.Painter;
import gx.rendering.GraphicsProfile;
import gx.rendering.RenderContext;
import gx.rendering.BatchEnds;
import gx.rendering.RenderStats;
import gx.rendering.SamplerState;
import gx.system.System;
import gx.telemetry.Profile;
import gx.text.TextField;
import gx.textures.RenderTexture;
import gx.textures.Texture;
import gx.textures.TextureSmoothing;
import gx.ui.Control;
import gx.ui.Theme;
import gx.utils.CursorStyle;
import gx.utils.TimeTools;
import gx.video.Video;
import gx.rendering.TextureHandle;
import gx.display.BitmapData;

/**
 * Owns a Graphaxe stage, renderer, input processors, assets, and frame pacing state for one running
 * Graphaxe view.
 *
 * @event UncaughtErrorEvent.UNCAUGHT_ERROR Dispatched when the runtime catches an uncaught error before rethrowing or faulting permanently.
 */
class GraphaxeRuntime extends EventDispatcher
{
	private static final PRESENT_NEAREST_SAMPLER:SamplerState = new SamplerState(TextureSmoothing.NONE);
	private static final PRESENT_LINEAR_SAMPLER:SamplerState = new SamplerState(TextureSmoothing.BILINEAR);
	// Profiler zones. Without `-D telemetry` these are the constant 0 and every Profile call compiles away.
	private static final ZONE_UPDATE:Int = Profile.zone("runtime.update");
	private static final ZONE_UPDATE_POINTER:Int = Profile.zone("runtime.update.pointer");
	private static final ZONE_UPDATE_ENTER_FRAME:Int = Profile.zone("runtime.update.enterFrame");
	private static final ZONE_UPDATE_MOVIE_CLIPS:Int = Profile.zone("runtime.update.movieClips");
	private static final ZONE_UPDATE_SCHEDULER:Int = Profile.zone("runtime.update.scheduler");
	private static final ZONE_RENDER:Int = Profile.zone("runtime.render");
	private static final ZONE_RENDER_SCENE:Int = Profile.zone("runtime.render.scene");
	private static final ZONE_RENDER_TELEMETRY:Int = Profile.zone("runtime.render.telemetry");

	/** The runtime currently active on this thread. */
	public static var current(default, null):GraphaxeRuntime;

	/** Shared audio engine used by runtime-owned asset playback. */
	public var audio(default, null):AudioEngine;

	/** Asset manager bound to this runtime. */
	public var assets(default, null):AssetManager;

	/** Boot-time runtime configuration. */
	public var config(default, null):GraphaxeConfig;

	/** The first uncaught fatal error that faulted the runtime, if any. */
	public var fatalError(default, null):haxe.Exception;

	/** The phase in which {@link fatalError} was raised. */
	public var fatalErrorPhase(default, null):UncaughtErrorPhase;

	/** Set to `true` after an uncaught error faults the runtime. */
	public var faulted(default, null):Bool = false;
	/** Host graphics are unavailable between loss and successful restoration; simulation may continue. */
	public var contextLost(default, null):Bool = false;
	private var contextAbandoned:Bool = false;
	private var contextLossCleanupFailed:Bool = false;

	/** Shared juggler for Graphaxe tweens and animations. */
	public var juggler(default, null):Juggler;
	/** Higher-order scheduler layered above the shared juggler and additional time domains. */
	public var scheduler(default, null):Scheduler;

	/** Timing counters captured during the last update phase. */
	public var lastUpdateMetrics(default, null):UpdatePhaseMetrics;

	/** Combined main-loop settings for this runtime. */
	public var mainLoop(get, set):MainLoopSettings;

	/** Active loop advancement mode. */
	public var mainLoopMode(get, set):MainLoopMode;

	/** Active high-level pacing profile. */
	public var mainLoopProfile(get, set):MainLoopProfile;

	/** Low-level stage renderer. */
	public var painter(default, null):Painter;

	/** The context the runtime renders with (for systems that keep GPU resources of their own, such as a region cache). */
	public var renderContext(get, never):RenderContext;

	private inline function get_renderContext():RenderContext
	{
		return context;
	}

	/** Application root display object created by the runtime root factory. */
	public var root(default, null):DisplayObject;

	/** Root stage for this runtime. */
	public var stage(default, null):Stage;

	/** Preferred target frame rate for the runtime-owned host loop. */
	public var targetFrameRate(get, set):Float;

	/** Theme applied to controls when they do not override it locally. */
	public var theme(get, set):Theme;

	/** Compatibility touch processor built on top of the pointer processor. */
	public var touchProcessor(default, null):TouchProcessor;
	/** Registry of scheduler-owned time domains for this runtime. */
	public var timeDomains(get, never):TimeDomainRegistry;

	/** Snapshot of the current native viewport. */
	public var viewport(get, never):Viewport;

	/** Requested vertical-sync behavior for the host loop. */
	public var vsyncMode(get, set):VSyncMode;

	/** Owning window when the runtime is hosted by {@link gx.runtime.Window}. */
	public var window(get, never):Window;

	/** Controls how much runtime metrics work Graphaxe performs per frame. */
	public var frameMetricsMode(get, set):FrameMetricsMode;

	/** Optional Graphaxe-owned antialiasing mode applied after the main stage render. */
	public var antialiasMode(get, set):AntialiasMode;

	/**
	 * Fraction of the native resolution the stage renders at, from 0.25 to 1 (the default). Below 1 the stage is drawn
	 * into an offscreen target that much smaller and stretched to the viewport with bilinear filtering: less fill and
	 * shading work for slower GPUs, at the cost of softer art and text. Antialiasing modes run on the smaller target.
	 */
	public var renderScale(get, set):Float;


	#if telemetry
	/** Lazy telemetry router used for profiler sinks and external trace export. */
	public var telemetry(get, never):RuntimeTelemetry;
	#end

	/** Enables per-update timing counters in {@link lastUpdateMetrics}. */
	public var updateMetricsEnabled:Bool = false;

	private var renderScaleValue:Float = 1.0;

	/**
	 * Skips drawing and presenting a frame when nothing changed since the last one presented: the stage was not
	 * invalidated, no render texture was drawn and no window event asked for a frame. The window keeps showing
	 * the last frame. Updates, timers and input still run every frame. Off by default; apps that are mostly
	 * still (tools, editors, chat clients) turn it on so an idle window stops redrawing at the frame rate.
	 */
	public var skipUnchangedFrames:Bool = false;

	/** With {@link skipUnchangedFrames}, a frame is still presented at least this often (seconds). */
	public var unchangedFrameKeepAlive:Float = 1.0;

	/**
	 * With {@link skipUnchangedFrames}, the frame rate the application drops to while this runtime's window is idle:
	 * no input for {@link idleFrameRateDelay} seconds and nothing animating (changes presented on back-to-back
	 * frames). Input, an animation or {@link requestPresent} restores the full rate at once. A caret blink or a
	 * clock that changes a few times a second keeps the idle rate. 0 (the default) never lowers it. Lime's frame
	 * rate belongs to the application, so only the main window's runtime paces it.
	 */
	public var idleFrameRate:Float = 0.0;

	/** Seconds without input or animation before {@link idleFrameRate} applies. */
	public var idleFrameRateDelay:Float = 1.0;

	private var presentRequested:Bool = true;
	private var lastPresentedAt:Float = 0.0;
	private var keepAliveFrame:Bool = false;
	private var lastInputAt:Float = 0.0;
	private var lastChangeAt:Float = 0.0;
	private var lastAnimatedAt:Float = 0.0;
	/** Called on input and present requests, so an idle-paced window returns to its full frame rate at once. */
	@:allow(gx._internal.lime)
	private var wakeListener:Void->Void;
	/** Optional coarse work sampling, independent of detailed telemetry. Null avoids its clocks. */
	public var workObserver(default, set):IRuntimeWorkObserver;
	private var pendingUpdateMilliseconds:Float = 0;
	private function set_workObserver(value:IRuntimeWorkObserver):IRuntimeWorkObserver {
		workObserver=value;pendingUpdateMilliseconds=0;
		if(painter!=null)painter.frameEndTimingEnabled=value!=null;
		return value;
	}

	private var context:RenderContext;
	private var textureUploadQueue:gx.textures.TextureUploadQueue;
	private var initializingTextureUploads:Bool = false;
	/** Optional defaults copied only by streams constructed without explicit options.
	 * Null preserves standalone GX defaults. Existing streams are never reconfigured.
	 */
	public var textureStreamDefaults:gx.textures.TextureStreamOptions;
	/** Shared, lazily created strip-upload owner. Advanced before each main render; no GXE policy. */
	public var textureUploads(get, never):gx.textures.TextureUploadQueue;
	private function get_textureUploads():gx.textures.TextureUploadQueue
	{
		return initializeTextureUploads();
	}
	/** Installs the shared queue once. The factory is called only if no queue exists;
	 * ownership transfers to this runtime, including disposal. No replacement of live
	 * leases, no implicit worker or loading policy. Custom factories run outside rendering.
	 */
	public function initializeTextureUploads(?factory:Void->gx.textures.TextureUploadQueue):gx.textures.TextureUploadQueue
	{
		if (disposed || faulted) throw new StateError("Runtime is unavailable for texture uploads.");
		if (textureUploadQueue == null)
		{
			if (initializingTextureUploads) throw new StateError("Reentrant texture upload initialization.");
			if (factory != null && (isRenderScopeActive() || explicitRenderDepth > 0 || renderFrameActive || mainRenderWorkActive))
				throw new StateError("Initialize texture uploads outside rendering.");
			initializingTextureUploads = true;
			try
			{
				var queue = factory != null ? factory() : new gx.textures.TextureUploadQueue(
					function() return Std.isOfType(context, gx.rendering.ITextureUploadContext) ? cast context : null,
					isRenderScopeActive, function() { if (window != null) window.activate(); });
				if (queue == null) throw new gx.errors.ArgumentError("Texture upload queue factory returned null.");
				if (disposed || faulted) { queue.dispose(); throw new StateError("Runtime became unavailable during upload initialization."); }
				textureUploadQueue = queue; initializingTextureUploads = false;
			}
			catch (error:Dynamic) { initializingTextureUploads = false; throw error; }
		}
		return textureUploadQueue;
	}
	@:allow(gx.textures.TextureStream)
	private function __invalidateStreamBacking():Void
	{
		if (painter != null) painter.invalidateRetainedScene();
	}
	private var ctrlKeyDown:Bool = false;
	private var disposed:Bool = false;
	/** Whether `audio` is the runtime's own to dispose, not one it was given. */
	private var ownsAudio:Bool = true;
	private var graphicsCapabilitiesPrimed:Bool = false;
	private var altKeyDown:Bool = false;
	private var commandKeyDown:Bool = false;
	private var lastRenderStats:RenderStats;
	private var mouseGlobalX:Float = 0.0;
	private var mouseGlobalY:Float = 0.0;
	private var mouseInStage:Bool = false;
	private var mainLoopSettingsApplier:Void->Void;
	private var antialiasSceneTexture:RenderTexture;
	private var antialiasStatsScratch:RenderStats;
	private var fxaaFilter:FXAAFilter;
	private var smaaFilter:SMAAFilter;
	private var pendingRenderTextureBundleRestore:Bool = false;
	private var renderTextureBundleStack:Array<RenderTextureBundleFrame>;
	private var renderFrameActive:Bool = false;
	private var mainRenderWorkActive:Bool = false;
	private var explicitRenderDepth:Int = 0;
	/** Monotonic main-stage render sequence, independent of optional detailed telemetry. */
	public var renderFrameIndex(default, null):Int = 0;
	private var renderRecoveryCount:Int = 0;
	private var renderRecoveryInProgress:Bool = false;
	private var renderPresentTransformHelper:Matrix;
	private var renderTextureQuadTransformHelper:Matrix;
	private var renderTextureTransformHelper:Matrix;
	private var renderTexturesDirtySinceLastRender:Bool = false;
	private var rootAttachDeferred:Bool = false;
	#if telemetry
	private var telemetryHooks:GraphaxeRuntimeTelemetryHooks;
	#end
	private var shiftKeyDown:Bool = false;
	private var pointerProcessor:PointerProcessor;
	private var themeValue:Theme;
	private var viewportState:Viewport;
	private var windowValue:Window;

	/**
	 * Creates a runtime and immediately builds its root display object.
	 *
	 * @param config Runtime configuration used to create the stage and main-loop policy.
	 * @param rootFactory Factory that creates the application root display object.
	 * @param context Render context bound to the host platform.
	 * @param assetBackend Optional asset backend to bind to the runtime asset manager.
	 * @param initialAssetCatalog Optional typed asset catalog attached before the root enters the stage.
	 * @param deferRootAttach If `true`, the root is built but not attached to the stage. Managed hosts use this to
	 * wire the host-window back-reference first and then attach via `__attachDeferredRoot`, so application
	 * `Event.ADDED_TO_STAGE` handlers observe a valid `stage.window`.
	 */
	public function new(config:GraphaxeConfig, rootFactory:Void->DisplayObject, context:RenderContext, ?assetBackend:IAssetBackend, ?initialAssetCatalog:AssetCatalog,
			deferRootAttach:Bool = false)
	{
		super();
		current = this;
		#if (cpp && windows && !graphaxe_normal_priority)
		// The thread that runs the frames, which makes the runtime: they come on time while another program keeps every processor busy (gx.system.ThreadPriority).
		gx.system.System.setThreadPriority(gx.system.ThreadPriority.HIGHEST);
		#end
		this.config = config;
		if (this.config != null && this.config.mainLoop == null)
		{
			this.config.mainLoop = new MainLoopSettings();
		}
		this.context = context;
		this.context.setGraphicsProfilePolicy(config.graphicsProfile, config.allowGraphicsProfileFallback);
		stage = new Stage(config.stageWidth, config.stageHeight);
		stage.graphaxeRuntime = this;
		viewportState = new Viewport(0, 0, config.stageWidth, config.stageHeight, config.contentScaleFactor);
		audio = new AudioEngine();
		juggler = new Juggler();
		scheduler = new Scheduler(juggler);
		lastUpdateMetrics = new UpdatePhaseMetrics();
		lastRenderStats = new RenderStats();
		painter = new Painter(this);
		assets = new AssetManager(assetBackend, audio);
		assets.setRenderContext(context);
		if (initialAssetCatalog != null) assets.setCatalog(initialAssetCatalog);
		pointerProcessor = new PointerProcessor(stage);
		touchProcessor = new TouchProcessor(pointerProcessor);
		fxaaFilter = new FXAAFilter();
		smaaFilter = new SMAAFilter();
		antialiasStatsScratch = new RenderStats();
		renderPresentTransformHelper = new Matrix();
		renderTextureBundleStack = [];
		renderTextureQuadTransformHelper = new Matrix();
		renderTextureTransformHelper = new Matrix();
		#if telemetry
		telemetryHooks = new GraphaxeRuntimeTelemetryHooks();
		telemetryHooks.bootstrap(this);
		#end
		themeValue = null;
		syncMainLoopMetrics();

		root = rootFactory();
		if (root != null)
		{
			if (deferRootAttach)
			{
				rootAttachDeferred = true;
			}
			else
			{
				stage.addChild(root);
			}
		}
	}

	/**
	 * Attaches a root whose stage attach was deferred at construction time.
	 *
	 * Managed hosts pass `deferRootAttach` when creating the runtime so the host-window back-reference is
	 * wired before `Event.ADDED_TO_STAGE` reaches application code, then call this exactly once afterwards.
	 */
	@:allow(gx.runtime.Window)
	@:allow(gx._internal.lime.GraphaxeApplication)
	private function __attachDeferredRoot():Void
	{
		if (!rootAttachDeferred) return;
		rootAttachDeferred = false;
		if (disposed || faulted || root == null || stage == null) return;
		if (root.parent == null) stage.addChild(root);
	}

	/**
	 * Replaces the asset backend used by this runtime.
	 *
	 * @param value The new asset backend.
	 */
	public function setAssetBackend(value:IAssetBackend):Void
	{
		if (disposed || faulted) return;
		assets.setBackend(value);
	}

	/**
	 * Replaces the audio engine used by this runtime and its asset manager. The one it made itself is disposed.
	 *
	 * @param value The audio engine to use, which stays yours to dispose: other runtimes may share it. `null` creates a
	 *   fresh default engine.
	 */
	public function setAudioEngine(value:AudioEngine):Void
	{
		if (disposed || faulted) return;
		if (value != null && value == audio) return;
		var previous = ownsAudio ? audio : null;
		ownsAudio = value == null;
		audio = value != null ? value : new AudioEngine();
		assets.setAudioEngine(audio);
		if (previous != null) previous.dispose();
	}

	/**
	 * Updates the native viewport size while keeping the logical stage size unchanged.
	 *
	 * @param width Native viewport width in physical pixels.
	 * @param height Native viewport height in physical pixels.
	 * @param pixelRatio Device pixel ratio for the viewport.
	 */
	public function resize(width:Int, height:Int, pixelRatio:Float = 1.0):Void
	{
		if (disposed || faulted) return;
		setViewport(0, 0, width, height, pixelRatio);
	}

	/**
	 * Applies a full host view layout update.
	 *
	 * @param stageWidth Logical stage width in Graphaxe points.
	 * @param stageHeight Logical stage height in Graphaxe points.
	 * @param viewWidth Host view width in logical units.
	 * @param viewHeight Host view height in logical units.
	 * @param viewportX Native viewport x-position in physical pixels.
	 * @param viewportY Native viewport y-position in physical pixels.
	 * @param viewportWidth Native viewport width in physical pixels.
	 * @param viewportHeight Native viewport height in physical pixels.
	 * @param pixelRatio Device pixel ratio for the viewport.
	 * @param contentScaleFactor Optional explicit content scale factor. Negative values let Graphaxe derive the factor from the viewport.
	 */
	public function applyViewLayout(stageWidth:Int, stageHeight:Int, viewWidth:Float, viewHeight:Float, viewportX:Int, viewportY:Int, viewportWidth:Int, viewportHeight:Int,
			pixelRatio:Float = 1.0, contentScaleFactor:Float = -1.0):Void
	{
		if (disposed || faulted) return;

		var stageChanged = stage.stageWidth != stageWidth || stage.stageHeight != stageHeight;
		var viewport = viewportState;
		var viewportChanged = viewport.x != viewportX
			|| viewport.y != viewportY
			|| viewport.width != viewportWidth
			|| viewport.height != viewportHeight
			|| viewport.pixelRatio != pixelRatio;
		var effectiveScaleFactor = contentScaleFactor > 0.0 ? contentScaleFactor : resolveContentScaleFactor(viewportWidth, viewportHeight, pixelRatio);
		var scaleChanged = config.contentScaleFactor != effectiveScaleFactor;

		if (stage.stageWidth != stageWidth) stage.stageWidth = stageWidth;
		if (stage.stageHeight != stageHeight) stage.stageHeight = stageHeight;

		viewport.setTo(viewportX, viewportY, viewportWidth, viewportHeight, pixelRatio);
		config.contentScaleFactor = effectiveScaleFactor;

		if (stageChanged || viewportChanged || scaleChanged)
		{
			// Resize drags can churn through many exact-size filter scratch targets in a few
			// frames. Drop any idle scratch textures immediately so VRAM follows the live view.
			FragmentFilter.trimScratchPools(this, true);
			stage.dispatchEvent(new ResizeEvent(viewWidth, viewHeight, pixelRatio));
		}
	}

	/**
	 * Updates the native viewport rectangle directly.
	 *
	 * @param x Native viewport x-position in physical pixels.
	 * @param y Native viewport y-position in physical pixels.
	 * @param width Native viewport width in physical pixels.
	 * @param height Native viewport height in physical pixels.
	 * @param pixelRatio Device pixel ratio for the viewport.
	 */
	public function setViewport(x:Int, y:Int, width:Int, height:Int, pixelRatio:Float = 1.0):Void
	{
		if (disposed || faulted) return;
		applyViewLayout(stage.stageWidth, stage.stageHeight, width / pixelRatio, height / pixelRatio, x, y, width, height, pixelRatio);
	}

	/**
	 * Advances input, stage events, movie clips, and the shared juggler.
	 *
	 * @param deltaSeconds Elapsed simulation time in seconds.
	 */
	public function advanceTime(deltaSeconds:Float):Void
	{
		if (disposed || faulted) return;
		Profile.begin(ZONE_UPDATE);
		var updateObserver=workObserver,workStart=updateObserver!=null ? TimeTools.nowSeconds() : 0;
		lastUpdateMetrics.reset();
		if (updateMetricsEnabled)
		{
			var startUs = nowUs();
			Profile.begin(ZONE_UPDATE_POINTER);
			pointerProcessor.advanceTime(deltaSeconds);
			Profile.end(ZONE_UPDATE_POINTER);
			Profile.begin(ZONE_UPDATE_ENTER_FRAME);
			stage.advanceEnterFrame(deltaSeconds, lastUpdateMetrics);
			Profile.end(ZONE_UPDATE_ENTER_FRAME);
			var movieClipStartUs = nowUs();
			Profile.begin(ZONE_UPDATE_MOVIE_CLIPS);
			lastUpdateMetrics.movieClipCount = stage.__advanceMovieClips(deltaSeconds);
			Profile.end(ZONE_UPDATE_MOVIE_CLIPS);
			lastUpdateMetrics.movieClipUs = nowUs() - movieClipStartUs;
			var jugglerStartUs = nowUs();
			Profile.begin(ZONE_UPDATE_SCHEDULER);
			scheduler.advanceTime(deltaSeconds);
			Profile.end(ZONE_UPDATE_SCHEDULER);
			lastUpdateMetrics.jugglerUs = nowUs() - jugglerStartUs;
			lastUpdateMetrics.totalUs = nowUs() - startUs;
		}
		else
		{
			Profile.begin(ZONE_UPDATE_POINTER);
			pointerProcessor.advanceTime(deltaSeconds);
			Profile.end(ZONE_UPDATE_POINTER);
			Profile.begin(ZONE_UPDATE_ENTER_FRAME);
			stage.advanceEnterFrame(deltaSeconds, null);
			Profile.end(ZONE_UPDATE_ENTER_FRAME);
			Profile.begin(ZONE_UPDATE_MOVIE_CLIPS);
			stage.__advanceMovieClips(deltaSeconds);
			Profile.end(ZONE_UPDATE_MOVIE_CLIPS);
			Profile.begin(ZONE_UPDATE_SCHEDULER);
			scheduler.advanceTime(deltaSeconds);
			Profile.end(ZONE_UPDATE_SCHEDULER);
		}
		if(updateObserver!=null && workObserver==updateObserver)pendingUpdateMilliseconds+=Math.max(0,(TimeTools.nowSeconds()-workStart)*1000);
		Profile.end(ZONE_UPDATE);
	}

	/** Makes the next frame draw and present even if nothing changed (a window exposed, restored or resized). */
	public function requestPresent():Void
	{
		presentRequested = true;
		if (wakeListener != null) wakeListener();
	}

	/**
	 * Whether the coming frame has to be drawn: always, unless {@link skipUnchangedFrames} is on and nothing
	 * changed since the last frame presented.
	 */
	public function needsFrame():Bool
	{
		if (contextLost) return false;
		if (!skipUnchangedFrames || presentRequested || renderTexturesDirtySinceLastRender || stage == null) return true;
		if (@:privateAccess stage._renderDirty) return true;
		keepAliveFrame = TimeTools.nowSeconds() - lastPresentedAt >= unchangedFrameKeepAlive;
		return keepAliveFrame;
	}

	/** Whether the window can run at {@link idleFrameRate}: no recent input and nothing animating. */
	@:allow(gx._internal.lime)
	private function idleForFramePacing():Bool
	{
		if (!skipUnchangedFrames || idleFrameRate <= 0.0) return false;
		var now = TimeTools.nowSeconds();
		return now - lastInputAt >= idleFrameRateDelay && now - lastAnimatedAt >= idleFrameRateDelay;
	}

	/** Records a presented frame: a change unless only the keep-alive asked for it. */
	private function notePresented(now:Float):Void
	{
		if (!keepAliveFrame)
		{
			// two changes closer than one and a half idle frames apart: something is animating
			if (idleFrameRate > 0.0 && now - lastChangeAt < Math.max(0.15, 1.5 / idleFrameRate)) lastAnimatedAt = now;
			lastChangeAt = now;
		}
		keepAliveFrame = false;
	}

	@:allow(gx.runtime.Window)
	private function noteInput():Void
	{
		lastInputAt = TimeTools.nowSeconds();
		if (wakeListener != null) wakeListener();
	}

	/**
	 * Renders the current stage.
	 *
	 * @param hostTransform Optional transform applied from the host view into the render target.
	 * @param clear Optional explicit clear flag. `null` uses {@link GraphaxeConfig.autoClear}.
	 * @param allowRetainedReuse If `true`, Graphaxe may reuse retained renderer state when safe.
	 * @return Render statistics for the draw.
	 */
	public function render(?hostTransform:Matrix, ?clear:Bool, allowRetainedReuse:Bool = true):RenderStats
	{
		if (disposed || faulted || contextLost) return new RenderStats();
		Profile.begin(ZONE_RENDER);
		var observer=workObserver,workStart=observer!=null ? TimeTools.nowSeconds() : 0;
		var endStart=painter.frameEndSeconds;
		if(observer!=null)observer.renderStarting(pendingUpdateMilliseconds,mainLoopProfile==MainLoopProfile.UNCAPPED ? 0 : targetFrameRate);
		pendingUpdateMilliseconds=0;
		renderFrameIndex++;
		presentRequested = false;
		lastPresentedAt = TimeTools.nowSeconds();
		notePresented(lastPresentedAt);
		mainRenderWorkActive = true;
		try
		{
			finalizePendingRenderTextureBundle();
			if (textureUploadQueue != null) textureUploadQueue.advance();
			if (hostTransform == null) hostTransform = new Matrix();
			if (clear == null) clear = config.autoClear;
			stage.advanceRender();
		}
		catch (error:Dynamic)
		{
			// renderStarting was already reported; the observer contract needs a matching completion.
			mainRenderWorkActive = false;
			if (observer != null) observer.renderCompleted(0, false);
			Profile.end(ZONE_RENDER);
			throw error;
		}
		renderFrameActive = true;
		try
		{
			var antialiasMode = get_antialiasMode();
			#if telemetry
			telemetryHooks.prepareFrame(this, painter);
			#end
			Profile.begin(ZONE_RENDER_SCENE);
			var stats = AntialiasModeTools.isEnabled(antialiasMode)
				? renderWithAntialiasing(antialiasMode, hostTransform, clear)
				: renderScaleValue < 1.0
				? renderScaled(hostTransform, clear)
				: painter.render(stage, context, viewportState, hostTransform, config.clearColor, config.clearAlpha, clear,
					allowRetainedReuse && !renderTexturesDirtySinceLastRender);
			Profile.end(ZONE_RENDER_SCENE);
			renderTexturesDirtySinceLastRender = false;
			cacheLastRenderStats(stats);
			#if telemetry
			Profile.begin(ZONE_RENDER_TELEMETRY);
			telemetryHooks.dispatchFrame(this, context, stats, lastUpdateMetrics, function(event) dispatchEvent(event));
			telemetryHooks.endFrame(this);
			Profile.end(ZONE_RENDER_TELEMETRY);
			#end
			renderFrameActive = false;
			mainRenderWorkActive = false;
			if(observer!=null)observer.renderCompleted(Math.max(0,(TimeTools.nowSeconds()-workStart-(painter.frameEndSeconds-endStart))*1000),true);
			Profile.end(ZONE_RENDER);
			#if telemetry
			telemetryHooks.finishFrameZones(this);
			#end
			return stats;
		}
		catch (error:Dynamic)
		{
			renderFrameActive = false;
			mainRenderWorkActive = false;
			if(observer!=null)observer.renderCompleted(0,false);
			writeRenderCatchLog(error);
			if (tryRecoverVulkanRenderFailure(error))
			{
				var recoveredStats = new RenderStats();
				cacheLastRenderStats(recoveredStats);
				Profile.end(ZONE_RENDER);
				return recoveredStats;
			}
			if (context != null && context.isFrameActive())
			{
				try
				{
					context.endFrame();
				}
				catch (_:Dynamic) {}
			}
			Profile.end(ZONE_RENDER);
			throw error;
		}
	}

	/**
	 * Returns a copy of the current native viewport state.
	 *
	 * @param out Optional viewport instance to reuse.
	 * @return A viewport snapshot for the current frame.
	 */
	public function getViewport(?out:Viewport):Viewport
	{
		return viewportState.clone(out);
	}

	@:dox(hide)
	@:noCompletion
	public inline function __isRenderFrameActive():Bool
	{
		return renderFrameActive;
	}

	/** Main-frame work includes automatic RENDER preparation, but not explicit captures.
	 * This is an accounting boundary, not a GPU frame or render-target scope.
	 */
	@:dox(hide)
	@:noCompletion
	public inline function __isMainRenderWorkActive():Bool
	{
		return mainRenderWorkActive && explicitRenderDepth == 0;
	}

	@:dox(hide)
	@:noCompletion
	public inline function __finalizePendingRenderTextureBundle():Void
	{
		finalizePendingRenderTextureBundle();
	}

	/**
	 * Reapplies the active theme to every control in the stage tree.
	 */
	public function reapplyTheme():Void
	{
		applyThemeRecursive(stage);
	}

	private inline function get_viewport():Viewport
	{
		return getViewport();
	}

	private inline function cacheLastRenderStats(stats:RenderStats):Void
	{
		if (lastRenderStats == null) lastRenderStats = new RenderStats();
		lastRenderStats.reset();
		if (stats != null) lastRenderStats.addFrom(stats);
	}

	#if telemetry
	private inline function get_telemetry():RuntimeTelemetry
	{
		return telemetryHooks.getTelemetry(this);
	}
	#end

	private inline function get_antialiasMode():AntialiasMode
	{
		var ret = config == null ? AntialiasMode.OFF : AntialiasModeTools.sanitize(config.antialiasMode);
		return ret;
	}

	private function set_antialiasMode(value:AntialiasMode):AntialiasMode
	{
		var resolved = AntialiasModeTools.sanitize(value);
		if (config == null) config = new GraphaxeConfig();
		if (AntialiasModeTools.equals(config.antialiasMode, resolved)) return resolved;
		var previous = AntialiasModeTools.sanitize(config.antialiasMode);
		config.antialiasMode = resolved;
		if (!AntialiasModeTools.isEnabled(resolved))
		{
			releaseAntialiasResources();
		}
		TextField.notifySceneAntialiasModeChanged(previous, resolved);
		return resolved;
	}

	private inline function get_timeDomains():TimeDomainRegistry
	{
		return scheduler != null ? scheduler.domains : null;
	}

	private inline function get_theme():Theme
	{
		var ret = themeValue != null ? themeValue : Theme.current;
		return ret;
	}

	private inline function get_window():Window
	{
		if (windowValue != null) return windowValue;

		// Hosted runtimes wire this back-reference before the root enters the stage, but a
		// directly constructed runtime can still be observed without explicit hosting, so
		// expose the currently active host window while this runtime is current.
		if (current == this)
		{
			return Window.current;
		}

		return null;
	}

	private function set_theme(value:Theme):Theme
	{
		themeValue = value;
		reapplyTheme();
		return get_theme();
	}

	private function renderWithAntialiasing(mode:AntialiasMode, hostTransform:Matrix, clear:Bool):RenderStats
	{
		return switch (mode)
		{
			case AntialiasMode.FXAA(_):
				renderWithFXAA(mode, hostTransform, clear);
			case AntialiasMode.SMAA(_):
				renderWithSMAA(mode, hostTransform, clear);
			case AntialiasMode.MSAA(_):
				renderWithMSAA(mode, hostTransform, clear);
			case AntialiasMode.OFF:
				painter.render(stage, context, viewportState, hostTransform, config.clearColor, config.clearAlpha, clear, false);
		};
	}

	private function renderWithFXAA(mode:AntialiasMode, hostTransform:Matrix, clear:Bool):RenderStats
	{
		if (fxaaFilter == null)
		{
			return painter.render(stage, context, viewportState, hostTransform, config.clearColor, config.clearAlpha, clear, false);
		}
		fxaaFilter.quality = AntialiasModeTools.getFXAAQuality(mode);

		var sceneTexture = ensureAntialiasSceneTexture(mode);
		if (sceneTexture == null)
		{
			return painter.render(stage, context, viewportState, hostTransform, config.clearColor, config.clearAlpha, clear, false);
		}

		var sceneTransform = getRenderTextureTransform(sceneTexture, null);
		if (sceneTransform == null)
		{
			renderTextureTransformHelper.identity();
			sceneTransform = renderTextureTransformHelper;
		}
		// Native-resolution subtrees are left out of the target and drawn over the presented result
		painter.deferNativeResolution = true;
		var sceneStats = painter.renderStageToTarget(stage, context, sceneTexture.renderTarget, sceneTexture.renderTarget.width, sceneTexture.renderTarget.height,
			sceneTransform, 0x000000, 0.0, true);
		painter.deferNativeResolution = false;
		antialiasStatsScratch.reset();
		fxaaFilter.setPassSize(sceneTexture.renderTarget.width, sceneTexture.renderTarget.height);
		renderPresentTransformHelper.identity();
		context.beginFrame(viewportState, renderPresentTransformHelper, config.clearColor, config.clearAlpha, clear, null);
		context.drawFilteredQuad(hostTransform, sceneTexture.width, sceneTexture.height, 1.0, BlendMode.NORMAL, sceneTexture, fxaaFilter);
		painter.drawDeferredNative(context, sceneTransform, hostTransform, viewportState);
		painter.finishContextFrame(context);

		antialiasStatsScratch.drawCalls = context.getDrawCallCount();
		antialiasStatsScratch.quads = context.getRenderedQuadCount();
		context.copyRenderPhaseMetrics(antialiasStatsScratch.rendererMetrics);
		antialiasStatsScratch.textureUploads = context.getTextureUploadCount();
		sceneStats.addFrom(antialiasStatsScratch);
		return sceneStats;
	}

	private function renderWithSMAA(mode:AntialiasMode, hostTransform:Matrix, clear:Bool):RenderStats
	{
		if (smaaFilter == null)
		{
			return painter.render(stage, context, viewportState, hostTransform, config.clearColor, config.clearAlpha, clear, false);
		}

		var sceneTexture = ensureAntialiasSceneTexture(mode);
		if (sceneTexture == null)
		{
			return painter.render(stage, context, viewportState, hostTransform, config.clearColor, config.clearAlpha, clear, false);
		}

		var sceneTransform = getRenderTextureTransform(sceneTexture, null);
		if (sceneTransform == null)
		{
			renderTextureTransformHelper.identity();
			sceneTransform = renderTextureTransformHelper;
		}

		// Native-resolution subtrees are left out of the target and drawn over the presented result
		painter.deferNativeResolution = true;
		var sceneStats = painter.renderStageToTarget(stage, context, sceneTexture.renderTarget, sceneTexture.renderTarget.width, sceneTexture.renderTarget.height,
			sceneTransform, 0x000000, 0.0, true);
		painter.deferNativeResolution = false;
		smaaFilter.quality = AntialiasModeTools.getSMAAQuality(mode);
		var filteredTexture = smaaFilter.process(context, this, sceneTexture, sceneTexture.renderTarget.width, sceneTexture.renderTarget.height);
		if (filteredTexture == null)
		{
			filteredTexture = sceneTexture;
		}

		antialiasStatsScratch.reset();
		renderPresentTransformHelper.identity();
		context.beginFrame(viewportState, renderPresentTransformHelper, config.clearColor, config.clearAlpha, clear, null);
		context.drawTexturedQuad(hostTransform, sceneTexture.width, sceneTexture.height, 1.0, BlendMode.NORMAL, filteredTexture, presentSampler());
		painter.drawDeferredNative(context, sceneTransform, hostTransform, viewportState);
		painter.finishContextFrame(context);
		if (filteredTexture != sceneTexture)
		{
			smaaFilter.releaseCacheTexture(filteredTexture);
		}

		antialiasStatsScratch.drawCalls = context.getDrawCallCount();
		antialiasStatsScratch.quads = context.getRenderedQuadCount();
		context.copyRenderPhaseMetrics(antialiasStatsScratch.rendererMetrics);
		antialiasStatsScratch.textureUploads = context.getTextureUploadCount();
		sceneStats.addFrom(antialiasStatsScratch);
		return sceneStats;
	}

	private function renderWithMSAA(mode:AntialiasMode, hostTransform:Matrix, clear:Bool):RenderStats
	{
		var samples = resolveRenderTargetMSAASamples(AntialiasModeTools.getMSAASamples(mode));
		if (samples < 2)
		{
			return painter.render(stage, context, viewportState, hostTransform, config.clearColor, config.clearAlpha, clear, false);
		}

		var sceneTexture = ensureAntialiasTexture(stage != null ? stage.stageWidth : (config != null ? config.stageWidth : 0),
			stage != null ? stage.stageHeight : (config != null ? config.stageHeight : 0),
			(config != null && config.contentScaleFactor > 0.0 ? config.contentScaleFactor : 1.0) * renderScaleValue, samples);
		if (sceneTexture == null)
		{
			return painter.render(stage, context, viewportState, hostTransform, config.clearColor, config.clearAlpha, clear, false);
		}

		var sceneTransform = getRenderTextureTransform(sceneTexture, null);
		if (sceneTransform == null)
		{
			renderTextureTransformHelper.identity();
			sceneTransform = renderTextureTransformHelper;
		}

		// Native-resolution subtrees are left out of the target and drawn over the presented result
		painter.deferNativeResolution = true;
		var sceneStats = painter.renderStageToTarget(stage, context, sceneTexture.renderTarget, sceneTexture.renderTarget.width, sceneTexture.renderTarget.height,
			sceneTransform, 0x000000, 0.0, true);
		painter.deferNativeResolution = false;
		antialiasStatsScratch.reset();
		renderPresentTransformHelper.identity();
		context.beginFrame(viewportState, renderPresentTransformHelper, config.clearColor, config.clearAlpha, clear, null);
		context.drawTexturedQuad(hostTransform, sceneTexture.width, sceneTexture.height, 1.0, BlendMode.NORMAL, sceneTexture, presentSampler());
		painter.drawDeferredNative(context, sceneTransform, hostTransform, viewportState);
		painter.finishContextFrame(context);

		antialiasStatsScratch.drawCalls = context.getDrawCallCount();
		antialiasStatsScratch.quads = context.getRenderedQuadCount();
		context.copyRenderPhaseMetrics(antialiasStatsScratch.rendererMetrics);
		antialiasStatsScratch.textureUploads = context.getTextureUploadCount();
		sceneStats.addFrom(antialiasStatsScratch);
		return sceneStats;
	}

	/** Renders the stage at {@link renderScale} into an offscreen target, then stretches it over the viewport. */
	private function renderScaled(hostTransform:Matrix, clear:Bool):RenderStats
	{
		var sceneTexture = ensureAntialiasTexture(stage != null ? stage.stageWidth : (config != null ? config.stageWidth : 0),
			stage != null ? stage.stageHeight : (config != null ? config.stageHeight : 0),
			(config != null && config.contentScaleFactor > 0.0 ? config.contentScaleFactor : 1.0) * renderScaleValue, 1);
		if (sceneTexture == null)
		{
			return painter.render(stage, context, viewportState, hostTransform, config.clearColor, config.clearAlpha, clear, false);
		}

		var sceneTransform = getRenderTextureTransform(sceneTexture, null);
		if (sceneTransform == null)
		{
			renderTextureTransformHelper.identity();
			sceneTransform = renderTextureTransformHelper;
		}

		// Native-resolution subtrees are left out of the target and drawn over the presented result
		painter.deferNativeResolution = true;
		var sceneStats = painter.renderStageToTarget(stage, context, sceneTexture.renderTarget, sceneTexture.renderTarget.width, sceneTexture.renderTarget.height,
			sceneTransform, 0x000000, 0.0, true);
		painter.deferNativeResolution = false;
		antialiasStatsScratch.reset();
		renderPresentTransformHelper.identity();
		context.beginFrame(viewportState, renderPresentTransformHelper, config.clearColor, config.clearAlpha, clear, null);
		context.drawTexturedQuad(hostTransform, sceneTexture.width, sceneTexture.height, 1.0, BlendMode.NORMAL, sceneTexture, PRESENT_LINEAR_SAMPLER);
		painter.drawDeferredNative(context, sceneTransform, hostTransform, viewportState);
		painter.finishContextFrame(context);

		antialiasStatsScratch.drawCalls = context.getDrawCallCount();
		antialiasStatsScratch.quads = context.getRenderedQuadCount();
		context.copyRenderPhaseMetrics(antialiasStatsScratch.rendererMetrics);
		antialiasStatsScratch.textureUploads = context.getTextureUploadCount();
		sceneStats.addFrom(antialiasStatsScratch);
		return sceneStats;
	}

	/** Nearest when the offscreen target matches the viewport pixel for pixel, bilinear when it's upscaled. */
	private inline function presentSampler():SamplerState
	{
		return renderScaleValue < 1.0 ? PRESENT_LINEAR_SAMPLER : PRESENT_NEAREST_SAMPLER;
	}

	private inline function get_renderScale():Float
	{
		return renderScaleValue;
	}

	private function set_renderScale(value:Float):Float
	{
		var resolved = Math.isNaN(value) ? 1.0 : Math.max(0.25, Math.min(1.0, value));
		if (resolved == renderScaleValue) return resolved;
		renderScaleValue = resolved;
		// Back at full scale with no antialiasing, the offscreen target has nothing left to do
		if (resolved >= 1.0 && !AntialiasModeTools.isEnabled(get_antialiasMode())) releaseAntialiasResources();
		requestPresent();
		return resolved;
	}

	private function ensureAntialiasTexture(width:Float, height:Float, scale:Float, sampleCount:Int):RenderTexture
	{
		var logicalWidth = width > 0.0 ? width : 0.0;
		var logicalHeight = height > 0.0 ? height : 0.0;
		var resolvedScale = scale > 0.0 ? scale : 1.0;
		var nativeWidth = Std.int(Math.max(1, Math.ceil(logicalWidth * resolvedScale)));
		var nativeHeight = Std.int(Math.max(1, Math.ceil(logicalHeight * resolvedScale)));
		if (logicalWidth <= 0.0 || logicalHeight <= 0.0) return null;

		if (antialiasSceneTexture != null)
		{
			var sameRuntime = antialiasSceneTexture.runtime == this;
			var sameLogicalSize = antialiasSceneTexture.width == logicalWidth && antialiasSceneTexture.height == logicalHeight;
			var sameNativeSize = antialiasSceneTexture.data != null
				&& antialiasSceneTexture.data.width == nativeWidth
				&& antialiasSceneTexture.data.height == nativeHeight;
			var sameSampleCount = antialiasSceneTexture.renderTarget != null && antialiasSceneTexture.renderTarget.sampleCount == (sampleCount > 1 ? sampleCount : 1);
			if (sameRuntime && sameLogicalSize && sameNativeSize && sameSampleCount)
			{
				return antialiasSceneTexture;
			}

			antialiasSceneTexture.dispose();
			antialiasSceneTexture = null;
		}

		antialiasSceneTexture = createRenderTexture(logicalWidth, logicalHeight, true, true, resolvedScale, sampleCount);
		return antialiasSceneTexture;
	}

	private function ensureAntialiasSceneTexture(mode:AntialiasMode):RenderTexture
	{
		var width = stage != null ? stage.stageWidth : (config != null ? config.stageWidth : 0);
		var height = stage != null ? stage.stageHeight : (config != null ? config.stageHeight : 0);
		var scale = (config != null && config.contentScaleFactor > 0.0 ? config.contentScaleFactor : 1.0) * renderScaleValue;
		var sampleCount = AntialiasModeTools.getMSAASamples(mode);
		return ensureAntialiasTexture(width, height, scale, sampleCount);
	}

	private function resolveRenderTargetMSAASamples(requested:Int):Int
	{
		if (requested <= 1 || context == null) return 1;
		var maxSamples = context.getMaxRenderTargetSamples();
		if (maxSamples < 2) return 1;
		if (requested <= maxSamples) return requested;
		if (maxSamples >= 16) return 16;
		if (maxSamples >= 8) return 8;
		if (maxSamples >= 4) return 4;
		return 2;
	}

	private function releaseAntialiasResources():Void
	{
		if (antialiasSceneTexture != null)
		{
			antialiasSceneTexture.dispose();
			antialiasSceneTexture = null;
		}
		if (fxaaFilter != null) fxaaFilter.releaseCacheTexture();
		if (smaaFilter != null) smaaFilter.releaseCacheTexture();
	}

	@:allow(gx.display.Stage)
	@:allow(gx.runtime.Window)
	private inline function __getViewportUnsafe():Viewport
	{
		return viewportState;
	}

	/**
	 * Advances and renders the runtime in one call.
	 *
	 * @param deltaSeconds Elapsed simulation time in seconds.
	 * @param hostTransform Optional transform applied from the host view into the render target.
	 * @param clear Optional explicit clear flag. `null` uses {@link GraphaxeConfig.autoClear}.
	 * @param allowRetainedReuse If `true`, Graphaxe may reuse retained renderer state when safe.
	 * @return Render statistics for the draw.
	 */
	public function step(deltaSeconds:Float, ?hostTransform:Matrix, ?clear:Bool, allowRetainedReuse:Bool = true):RenderStats
	{
		if (disposed || faulted) return new RenderStats();
		advanceTime(deltaSeconds);
		return render(hostTransform, clear, allowRetainedReuse);
	}

	/**
	 * Creates a render texture owned by this runtime.
	 *
	 * @param width Logical texture width in Graphaxe points.
	 * @param height Logical texture height in Graphaxe points.
	 * @param premultipliedAlpha Whether the texture should use premultiplied alpha.
	 * @param useDepthStencil Whether the backing target should allocate a depth-stencil attachment when supported.
	 * @param scale Optional explicit render scale. Negative values use the runtime content scale factor.
	 * @param sampleCount Requested multisample count. Values below `2` keep the single-sample path.
	 * @return A new render texture bound to this runtime.
	 * @throws StateError If the runtime has already been disposed or faulted.
	 */
	/**
		Renders the stage off-screen and hands back the pixels.

		Deliberately not a read of the back buffer. A back buffer only
		holds anything at the instant after a frame is presented, and
		WebGL throws it away entirely unless the context was created with
		`preserveDrawingBuffer` -- which costs a copy on every frame
		forever, to serve a call that happens rarely. Worse, it can only
		be read while the host is still compositing, so a hidden window or
		a backgrounded browser tab returns a cleared buffer and no error.

		Drawing into a render target instead sidesteps all of it: the draw
		is driven here rather than waited for, it needs no cooperation
		from the compositor, and it reads back through the same path on
		every backend because `captureRenderTarget` is on the context
		interface.

		The capture is antialiased as the screen is: under `MSAA` it draws
		with that many samples, and under `FXAA` or `SMAA` (passes over a
		presented frame, which a capture never is) with 4. Ask for a count
		with `samples`; it is clamped to what the context supports.

		```haxe
		var shot = GraphaxeRuntime.current.capture();
		```

		@param scale Pixel scale for the capture; defaults to the stage's.
		@param samples Multisample count; negative follows `antialiasMode`, below 2 draws single-sampled.
		@return The stage as pixels, or null if there is nothing to draw.
	**/
	public function capture(scale:Float = -1.0, samples:Int = -1):BitmapData
	{
		if (disposed || faulted || contextLost || stage == null) return null;

		var width:Float = stage.stageWidth;
		var height:Float = stage.stageHeight;
		if (width <= 0.0 || height <= 0.0) return null;

		var target:RenderTexture = createRenderTexture(width, height, true, true, scale, captureSampleCount(samples));

		try
		{
			// Clear like a presented frame does, so a capture shows what is on screen
			renderToTexture(target, stage, null, 1.0, true, config.clearColor, config.clearAlpha);
			var pixels:BitmapData = context.captureRenderTarget(target.renderTarget);
			target.dispose();
			return pixels;
		}
		catch (error:Dynamic)
		{
			target.dispose();
			throw error;
		}
	}

	/** `capture`'s multisample count: `samples` if given, else from `antialiasMode`; clamped to the context's limit. **/
	private function captureSampleCount(samples:Int):Int
	{
		if (samples < 0)
		{
			samples = switch (get_antialiasMode())
			{
				case AntialiasMode.MSAA(count): count;
				case AntialiasMode.FXAA(_), AntialiasMode.SMAA(_): 4;
				case AntialiasMode.OFF: 1;
			};
		}
		if (samples < 2) return 1;
		var limit = context.getMaxRenderTargetSamples();
		return limit < 2 ? 1 : Std.int(Math.min(samples, limit));
	}

	public function createRenderTexture(width:Float, height:Float, premultipliedAlpha:Bool = true, useDepthStencil:Bool = true, scale:Float = -1.0,
			sampleCount:Int = 1):RenderTexture
	{
		if (disposed) throw new StateError("Cannot create a RenderTexture after GraphaxeRuntime.dispose().");
		if (faulted) throw new StateError("Cannot create a RenderTexture after an uncaught Graphaxe runtime error.");
		return new RenderTexture(this, width, height, premultipliedAlpha, useDepthStencil, scale, sampleCount);
	}

	/**
	 * Renders a display object into a render texture.
	 *
	 * @param texture Target render texture.
	 * @param object Display object to draw.
	 * @param transform Optional transform applied when rendering the object.
	 * @param alpha Additional alpha multiplier.
	 * @param clear If `true`, clears the render target before drawing.
	 * @param clearColor Clear color in `0xRRGGBB` form.
	 * @param clearAlpha Clear alpha.
	 * @return Render statistics for the offscreen draw.
	 */
	public function renderToTexture(texture:RenderTexture, object:DisplayObject, ?transform:Matrix, alpha:Float = 1.0, clear:Bool = true, clearColor:Int = 0x000000,
			clearAlpha:Float = 0.0):RenderStats
	{
		if (disposed || faulted || contextLost) return new RenderStats();
		finalizePendingRenderTextureBundle();
		renderTexturesDirtySinceLastRender = true;
		var resolvedTransform = getRenderTextureTransform(texture, transform);
		var stats:RenderStats;
		explicitRenderDepth++;
		try
		{
			stats = painter.renderToTarget(object, context, texture.renderTarget, texture.renderTarget.width, texture.renderTarget.height, resolvedTransform, alpha, clearColor,
				clearAlpha, clear);
		}
		catch (error:Dynamic)
		{
			explicitRenderDepth--;
			throw error;
		}
		explicitRenderDepth--;
		markRenderTextureContentUpdated(texture);
		return stats;
	}

	/**
	 * Renders a display object into a render texture without returning a new stats object.
	 *
	 * @param texture Target render texture.
	 * @param object Display object to draw.
	 * @param transform Optional transform applied when rendering the object.
	 * @param alpha Additional alpha multiplier.
	 * @param clear If `true`, clears the render target before drawing.
	 * @param clearColor Clear color in `0xRRGGBB` form.
	 * @param clearAlpha Clear alpha.
	 */
	public function renderToTextureInline(texture:RenderTexture, object:DisplayObject, ?transform:Matrix, alpha:Float = 1.0, clear:Bool = true, clearColor:Int = 0x000000,
			clearAlpha:Float = 0.0):Void
	{
		if (disposed || faulted || contextLost) return;
		finalizePendingRenderTextureBundle();
		renderTexturesDirtySinceLastRender = true;
		var beforeDrawCalls = context.getDrawCallCount();
		var resolvedTransform = getRenderTextureTransform(texture, transform);
		explicitRenderDepth++;
		// Inline targets participate in bundle nesting too. A RenderView in their
		// display tree must restore this target, not the enclosing bundle's target.
		renderTextureBundleStack.push(new RenderTextureBundleFrame(texture, beforeDrawCalls, false));
		try
		{
			painter.renderToTargetInline(object, context, texture.renderTarget, texture.renderTarget.width, texture.renderTarget.height, resolvedTransform, alpha, clearColor, clearAlpha,
				clear);
		}
		catch (error:Dynamic)
		{
			renderTextureBundleStack.pop();
			explicitRenderDepth--;
			throw error;
		}
		renderTextureBundleStack.pop();
		explicitRenderDepth--;
		markRenderTextureContentUpdated(texture);
		lastUpdateMetrics.offscreenPassCount++;
		lastUpdateMetrics.offscreenDrawCallCount += getDrawCallDelta(beforeDrawCalls);
	}

	/**
	 * Clears a render texture without drawing a display object.
	 *
	 * @param texture Target render texture.
	 * @param clearColor Clear color in `0xRRGGBB` form.
	 * @param clearAlpha Clear alpha.
	 */
	public function clearRenderTextureInline(texture:RenderTexture, clearColor:Int = 0x000000, clearAlpha:Float = 0.0):Void
	{
		if (disposed || faulted || contextLost || texture == null) return;

		var activeFrame = getActiveRenderTextureBundleFrame();
		if (activeFrame != null && activeFrame.texture == texture)
		{
			context.clearCurrentRenderTarget(clearColor, clearAlpha, true, texture.data != null && texture.data.premultipliedAlpha);
			return;
		}

		beginRenderTextureBundle(texture, false, clearColor, clearAlpha);
		var clearError:Dynamic = null;
		try
		{
			context.clearCurrentRenderTarget(clearColor, clearAlpha, true, texture.data != null && texture.data.premultipliedAlpha);
		}
		catch (error:Dynamic)
		{
			clearError = error;
		}
		endRenderTextureBundle(texture);
		if (clearError != null) throw clearError;
	}

	/**
	 * Draws a texture into a render texture using a direct textured-quad path when possible.
	 *
	 * Trimmed or rotated source textures automatically fall back to the display-object draw path so
	 * their atlas geometry remains correct.
	 *
	 * @param texture Target render texture.
	 * @param sourceTexture Source texture to sample.
	 * @param x Destination x-position in render-texture logical coordinates.
	 * @param y Destination y-position in render-texture logical coordinates.
	 * @param samplerState Optional sampler override used for the copy draw.
	 */
	public function drawTextureToRenderTextureInline(texture:RenderTexture, sourceTexture:Texture, x:Float = 0.0, y:Float = 0.0, ?samplerState:SamplerState):Void
	{
		if (disposed || faulted || contextLost || texture == null || sourceTexture == null) return;

		var activeFrame = getActiveRenderTextureBundleFrame();
		if (!canDirectDrawTextureIntoRenderTexture(sourceTexture) || (activeFrame != null && activeFrame.texture == texture))
		{
			drawTextureToRenderTextureWithDisplayObject(texture, sourceTexture, x, y, samplerState);
			return;
		}

		beginRenderTextureBundle(texture, false, 0x000000, 0.0);
		var drawError:Dynamic = null;
		try
		{
			renderTextureQuadTransformHelper.setTo(1.0, 0.0, 0.0, 1.0, x, y);
			var resolvedTransform = getRenderTextureTransform(texture, renderTextureQuadTransformHelper);
			context.drawTexturedQuad(resolvedTransform, sourceTexture.width, sourceTexture.height, 1.0, BlendMode.NORMAL, sourceTexture, samplerState);
		}
		catch (error:Dynamic)
		{
			drawError = error;
		}
		endRenderTextureBundle(texture);
		if (drawError != null) throw drawError;
	}

	/**
	 * Draws a texture into a regular sampled texture using a direct GPU copy path.
	 *
	 * Unlike {@link drawTextureToRenderTextureInline}, this targets a normal sampled texture page
	 * instead of a persistent render target. The destination texture must not be compressed.
	 *
	 * @param texture Target sampled texture.
	 * @param sourceTexture Source texture to sample.
	 * @param x Destination x-position in texture logical coordinates.
	 * @param y Destination y-position in texture logical coordinates.
	 * @param samplerState Optional sampler override used for the copy draw.
	 */
	public function drawTextureToTextureInline(texture:Texture, sourceTexture:Texture, x:Float = 0.0, y:Float = 0.0, ?samplerState:SamplerState):Void
	{
		if (disposed || faulted || contextLost || texture == null || sourceTexture == null) return;
		if (Std.isOfType(texture, RenderTexture))
		{
			drawTextureToRenderTextureInline(cast texture, sourceTexture, x, y, samplerState);
			return;
		}

		context.drawTextureToTexture(texture, sourceTexture, x, y, samplerState);
	}

	/**
	 * Releases host-side video resources previously attached to the runtime.
	 *
	 * @param video The video resource to release.
	 */
	public function releaseVideo(video:Video):Void
	{
		if (disposed || context == null || video == null) return;
		context.releaseVideo(video);
	}

	// `interop` is reserved for external GL writers like NanoVG that mutate the
	// active render target outside Graphaxe's normal batch/program flow.
	/**
	 * Begins a batched render-to-texture bundle.
	 *
	 * @param texture Target render texture.
	 * @param clear If `true`, clears the target before the first draw in the bundle.
	 * @param clearColor Clear color in `0xRRGGBB` form.
	 * @param clearAlpha Clear alpha.
	 * @param interop If `true`, Graphaxe preserves extra state for external GL writers that mutate the target between bundle draws.
	 */
	public function beginRenderTextureBundle(texture:RenderTexture, clear:Bool = true, clearColor:Int = 0x000000, clearAlpha:Float = 0.0, interop:Bool = false):Void
	{
		if (disposed || faulted || contextLost) return;
		var activeFrame = getActiveRenderTextureBundleFrame();
		if (activeFrame != null && activeFrame.texture == texture) return;

		renderTextureBundleStack.push(new RenderTextureBundleFrame(texture, context.getDrawCallCount(), interop));
		renderTexturesDirtySinceLastRender = true;
		if (activeFrame != null)
		{
			painter.beginTargetBundle(context, texture.renderTarget, texture.renderTarget.width, texture.renderTarget.height, clearColor, clearAlpha, clear, interop);
		}
		else if (pendingRenderTextureBundleRestore)
		{
			painter.switchTargetBundle(context, texture.renderTarget, texture.renderTarget.width, texture.renderTarget.height, clearColor, clearAlpha, clear, interop);
			pendingRenderTextureBundleRestore = false;
		}
		else
		{
			painter.beginTargetBundle(context, texture.renderTarget, texture.renderTarget.width, texture.renderTarget.height, clearColor, clearAlpha, clear, interop);
		}
	}

	/**
	 * Draws into the active render-texture bundle.
	 *
	 * @param texture Target render texture that owns the active bundle.
	 * @param object Display object to draw.
	 * @param transform Optional transform applied when rendering the object.
	 * @param alpha Additional alpha multiplier.
	 */
	public function drawToRenderTextureBundle(texture:RenderTexture, object:DisplayObject, ?transform:Matrix, alpha:Float = 1.0):Void
	{
		if (disposed || faulted || contextLost) return;
		var activeFrame = getActiveRenderTextureBundleFrame();
		if (activeFrame == null || activeFrame.texture != texture)
		{
			renderToTextureInline(texture, object, transform, alpha, true, 0x000000, 0.0);
			return;
		}

		painter.drawInlineObject(object, context, getRenderTextureTransform(texture, transform), alpha);
	}

	/**
	 * Ends the active render-texture bundle for the given texture.
	 *
	 * @param texture Target render texture whose bundle should end.
	 */
	public function endRenderTextureBundle(texture:RenderTexture):Void
	{
		if (disposed || faulted || contextLost) return;
		var activeFrame = getActiveRenderTextureBundleFrame();
		if (activeFrame == null || activeFrame.texture != texture) return;
		renderTextureBundleStack.pop();

		var parentFrame = getActiveRenderTextureBundleFrame();
		if (parentFrame != null)
		{
			painter.endTargetBundle(context);
			painter.resumeTargetBundle(parentFrame.texture.renderTarget, parentFrame.texture.renderTarget.width, parentFrame.texture.renderTarget.height, parentFrame.interop);
			pendingRenderTextureBundleRestore = false;
		}
		else if (renderFrameActive)
		{
			painter.suspendTargetBundle(context);
			pendingRenderTextureBundleRestore = true;
		}
		else
		{
			painter.endTargetBundle(context);
			pendingRenderTextureBundleRestore = false;
		}
		lastUpdateMetrics.offscreenPassCount++;
		lastUpdateMetrics.offscreenDrawCallCount += getRenderTextureBundleDrawCallDelta(activeFrame);
		markRenderTextureContentUpdated(texture);
	}

	@:allow(gx.textures.RenderTexture)
	private function __detachRenderTextureBundle(texture:RenderTexture):Void
	{
		if (texture == null || renderTextureBundleStack.length == 0) return;

		while (isRenderTextureBundleActive(texture))
		{
			endRenderTextureBundle(texture);
		}

		if (renderTextureBundleStack.length == 0) return;

		var writeIndex = 0;
		for (readIndex in 0...renderTextureBundleStack.length)
		{
			var frame = renderTextureBundleStack[readIndex];
			if (frame != null && frame.texture == texture)
			{
				continue;
			}

			renderTextureBundleStack[writeIndex] = frame;
			writeIndex++;
		}

		renderTextureBundleStack.resize(writeIndex);
	}

	/**
	 * Reports whether a render texture currently owns the active bundle.
	 *
	 * @param texture Render texture to test.
	 * @return `true` when the texture is at the top of the active bundle stack.
	 */
	public function isRenderTextureBundleActive(texture:RenderTexture):Bool
	{
		var activeFrame = getActiveRenderTextureBundleFrame();
		return activeFrame != null && activeFrame.texture == texture;
	}

	private function getRenderTextureTransform(texture:RenderTexture, transform:Matrix):Matrix
	{
		if (texture == null || texture.scale == 1.0)
		{
			return transform;
		}

		var scale = texture.scale;
		var resolved = renderTextureTransformHelper;
		if (transform != null) resolved.copyFrom(transform);
		else resolved.identity();
		resolved.a *= scale;
		resolved.b *= scale;
		resolved.c *= scale;
		resolved.d *= scale;
		resolved.tx *= scale;
		resolved.ty *= scale;
		return resolved;
	}

	private function drawTextureToRenderTextureWithDisplayObject(texture:RenderTexture, sourceTexture:Texture, x:Float, y:Float, ?samplerState:SamplerState):Void
	{
		var image = new Image(sourceTexture);
		var drawError:Dynamic = null;
		try
		{
			if (samplerState != null) image.textureSmoothing = samplerState.smoothing;
			image.x = x;
			image.y = y;

			var activeFrame = getActiveRenderTextureBundleFrame();
			if (activeFrame != null && activeFrame.texture == texture)
			{
				drawToRenderTextureBundle(texture, image, null, 1.0);
			}
			else if (activeFrame != null)
			{
				beginRenderTextureBundle(texture, false, 0x000000, 0.0);
				try
				{
					drawToRenderTextureBundle(texture, image, null, 1.0);
				}
				catch (error:Dynamic)
				{
					drawError = error;
				}
				endRenderTextureBundle(texture);
			}
			else
			{
				renderToTextureInline(texture, image, null, 1.0, false, 0x000000, 0.0);
			}
		}
		catch (error:Dynamic)
		{
			drawError = error;
		}
		image.dispose();
		if (drawError != null) throw drawError;
	}

	private static inline function canDirectDrawTextureIntoRenderTexture(texture:Texture):Bool
	{
		return texture != null && !texture.rotated && texture.frame == null;
	}

	/**
	 * Queues a pointer event for processing on the next update.
	 *
	 * @param id Stable pointer identifier.
	 * @param phase Pointer phase to enqueue.
	 * @param x Pointer x-position in stage coordinates.
	 * @param y Pointer y-position in stage coordinates.
	 * @param deviceType Pointer device type.
	 * @param pressure Pointer pressure when known.
	 * @param width Approximate pointer contact width.
	 * @param height Approximate pointer contact height.
	 * @param button Active button for mouse-like devices, or `-1` when unavailable.
	 * @param shiftKey Optional Shift state. `null` reuses the cached state.
	 * @param ctrlKey Optional Control state. `null` reuses the cached state.
	 * @param altKey Optional Alt state. `null` reuses the cached state.
	 * @param commandKey Optional Command or Meta state. `null` reuses the cached state.
	 * @param cancelled Whether this pointer event represents a cancellation.
	 * @param tiltX Pen tilt along x in degrees, or null when unavailable.
	 * @param tiltY Pen tilt along y in degrees, or null when unavailable.
	 */
	public function enqueuePointer(id:Int, phase:PointerPhase, x:Float, y:Float, deviceType:PointerDeviceType = PointerDeviceType.UNKNOWN, pressure:Float = 1.0,
			width:Float = 1.0, height:Float = 1.0, button:Int = -1, ?shiftKey:Bool, ?ctrlKey:Bool, ?altKey:Bool, ?commandKey:Bool,
			cancelled:Bool = false, ?tiltX:Float, ?tiltY:Float):Void
	{
		if (disposed || faulted) return;
		noteInput();
		var resolvedShift = shiftKey != null ? shiftKey : shiftKeyDown;
		var resolvedCtrl = ctrlKey != null ? ctrlKey : ctrlKeyDown;
		var resolvedAlt = altKey != null ? altKey : altKeyDown;
		var resolvedCommand = commandKey != null ? commandKey : commandKeyDown;
		updateModifierState(resolvedShift, resolvedCtrl, resolvedAlt, resolvedCommand);
		if (deviceType == PointerDeviceType.MOUSE)
		{
			mouseGlobalX = x;
			mouseGlobalY = y;
			mouseInStage = stage != null && x >= 0.0 && y >= 0.0 && x <= stage.stageWidth && y <= stage.stageHeight;
		}
		pointerProcessor.enqueue(id, phase, x, y, deviceType, pressure, width, height, button, resolvedShift, resolvedCtrl, resolvedAlt, resolvedCommand,
			cancelled, tiltX, tiltY);
		if (!cancelled && phase == PointerPhase.BEGAN && (deviceType != PointerDeviceType.MOUSE || button == 0))
		{
			focusNearestControlAt(x, y);
		}
	}

	/** Cancels all active pointers immediately. */
	public function cancelPointers():Void
	{
		if (pointerProcessor != null) pointerProcessor.cancelPointers();
	}

	/** Signals that the mouse has left the stage bounds. */
	public function enqueueMouseLeftStage():Void
	{
		if (disposed || faulted || pointerProcessor == null) return;
		mouseInStage = false;
		pointerProcessor.enqueueMouseLeftStage();
	}

	/** Clears only the runtime's cached mouse-in-stage state. */
	public function clearMouseState():Void
	{
		mouseInStage = false;
	}

	/** Drops active input and cached modifiers when the host window loses focus. */
	public function resetInputState():Void
	{
		cancelPointers();
		clearMouseState();
		updateModifierState(false, false, false, false);
		if (pointerProcessor != null) pointerProcessor.setModifierState(false, false, false, false);
	}

	/**
	 * Dispatches a mouse wheel event through the current pointer target.
	 *
	 * @param deltaX Horizontal wheel delta.
	 * @param deltaY Vertical wheel delta.
	 * @param deltaMode Wheel delta units.
	 * @param shiftKey Optional explicit Shift state. `null` reuses the cached modifier state.
	 * @param ctrlKey Optional explicit Control state. `null` reuses the cached modifier state.
	 * @param altKey Optional explicit Alt state. `null` reuses the cached modifier state.
	 * @param commandKey Optional explicit Command or Meta state. `null` reuses the cached modifier state.
	 */
	public function handleMouseWheel(deltaX:Float, deltaY:Float, deltaMode:MouseWheelDeltaMode = MouseWheelDeltaMode.UNKNOWN, ?shiftKey:Null<Bool>,
			?ctrlKey:Null<Bool>, ?altKey:Null<Bool>, ?commandKey:Null<Bool>):Void
	{
		if (disposed || faulted) return;
		noteInput();
		var resolvedShift = shiftKey != null ? shiftKey : shiftKeyDown;
		var resolvedCtrl = ctrlKey != null ? ctrlKey : ctrlKeyDown;
		var resolvedAlt = altKey != null ? altKey : altKeyDown;
		var resolvedCommand = commandKey != null ? commandKey : commandKeyDown;
		updateModifierState(resolvedShift, resolvedCtrl, resolvedAlt, resolvedCommand);
		pointerProcessor.setModifierState(resolvedShift, resolvedCtrl, resolvedAlt, resolvedCommand);

		var target = resolvePointerTarget();
		var mousePointer = pointerProcessor != null ? pointerProcessor.getCurrentPointer(0, PointerDeviceType.MOUSE) : null;
		var event = new MouseEvent(MouseEvent.MOUSE_WHEEL, mousePointer, null, resolvedShift, resolvedCtrl, resolvedAlt, resolvedCommand, true, deltaX, deltaY, deltaMode);
		if (target != null) target.dispatchBubbleEvent(event);
		else if (stage != null) stage.dispatchEvent(event);
	}

	/**
	 * Predicts the tap count for the next mouse press at a stage position.
	 *
	 * @param globalX Mouse x-position in stage coordinates.
	 * @param globalY Mouse y-position in stage coordinates.
	 * @param button Mouse button index.
	 * @return The predicted tap count.
	 */
	public function predictMouseTapCount(globalX:Float, globalY:Float, button:Int = 0):Int
	{
		var ret =  pointerProcessor != null ? pointerProcessor.__predictTapCount(globalX, globalY, PointerDeviceType.MOUSE, button) : 0;
		return ret;
	}

	/**
	 * Resolves the cursor style for the current pointer target.
	 *
	 * @return The cursor style Graphaxe wants the host to display.
	 */
	public function resolveCursor():CursorStyle
	{
		if (disposed || faulted || !mouseInStage || stage == null) return CursorStyle.DEFAULT;
		var target = resolvePointerTarget();
		while (target != null)
		{
			var cursor = target.cursor;
			if (cursor != CursorStyle.INHERIT) return cursor;
			target = target.parent;
		}
		return CursorStyle.DEFAULT;
	}

	/**
	 * Handles an uncaught runtime error and rethrows it if no listener marks it as handled.
	 *
	 * @param phase Runtime phase in which the error occurred.
	 * @param error Original error object.
	 * @throws GraphaxeError When the error is unhandled.
	 */
	public function handleUncaughtError(phase:UncaughtErrorPhase, error:Dynamic):Void
	{
		var exception = GraphaxeError.from(error);
		if (fatalError == null)
		{
			fatalError = exception;
			fatalErrorPhase = phase;
		}

		if (hasEventListener(UncaughtErrorEvent.UNCAUGHT_ERROR))
		{
			var event = new UncaughtErrorEvent(exception, phase);
			dispatchEvent(event);
			if (event.handled) return;
		}

		reportUncaughtError(exception, phase);
		#if graphaxe_nonblocking_uncaught_errors
		return;
		#else
		faulted = true;
		throw exception;
		#end
	}

	private function reportUncaughtError(exception:haxe.Exception, phase:UncaughtErrorPhase):Void
	{
		var details = formatUncaughtErrorDetails(exception, phase);
		trace(details);
		writeUncaughtErrorLog(details);
		#if !graphaxe_nonblocking_uncaught_errors
		System.reportError("Uncaught Graphaxe runtime error during `" + Std.string(phase) + "`.\n\n" + exception.message, details);
		#end
	}

	private static function formatUncaughtErrorDetails(exception:haxe.Exception, phase:UncaughtErrorPhase):String
	{
		var details = exception != null ? exception.details() : "Unknown Graphaxe runtime error.";
		var stack = haxe.CallStack.exceptionStack();
		if (stack != null && stack.length > 0)
		{
			var stackText = haxe.CallStack.toString(stack);
			if (stackText != null && stackText.length > 0 && details.indexOf(stackText) < 0)
			{
				details += "\n" + stackText;
			}
		}
		return "Uncaught Graphaxe runtime error during `" + Std.string(phase) + "`.\n\n" + details;
	}

	private static function writeUncaughtErrorLog(details:String):Void
	{
		#if sys
		try
		{
			var output = sys.io.File.append("graphaxe-runtime-errors.log", false);
			output.writeString("[" + Date.now().toString() + "]\n" + details + "\n\n");
			output.close();
		}
		catch (_:Dynamic) {}
		#end
	}

	private static function writeRenderCatchLog(error:Dynamic):Void
	{
		#if (sys && (debug || graphaxe_vulkan_bootstrap_log))
		try
		{
			var details = "GraphaxeRuntime.render caught: " + Std.string(error);
			var stack = haxe.CallStack.exceptionStack();
			if (stack != null && stack.length > 0)
			{
				details += "\n" + haxe.CallStack.toString(stack);
			}
			var output = sys.io.File.append("graphaxe-render-catch.log", false);
			output.writeString("[" + Date.now().toString() + "]\n" + details + "\n\n");
			output.close();
		}
		catch (_:Dynamic) {}
		#end
	}

	private function tryRecoverVulkanRenderFailure(error:Dynamic):Bool
	{
		if (disposed || faulted || context == null || renderRecoveryInProgress)
		{
			return false;
		}
		try
		{
			if (context.getGPUBackend() != GPUBackend.VULKAN)
			{
				return false;
			}
		}
		catch (_:Dynamic)
		{
			return false;
		}

		var message = Std.string(error);
		if (!isRecoverableVulkanRenderFailure(message))
		{
			return false;
		}

		renderRecoveryInProgress = true;
		renderRecoveryCount++;
		writeRenderRecoveryLog("recovering Vulkan render context after render failure #" + renderRecoveryCount, error);
		var recovered = false;
		try
		{
			renderTextureBundleStack.resize(0);
			pendingRenderTextureBundleRestore = false;
			renderTexturesDirtySinceLastRender = true;
			graphicsCapabilitiesPrimed = false;
			context.invalidate();
			primeGraphicsCapabilities();
			writeRenderRecoveryLog("Vulkan render context recovery complete #" + renderRecoveryCount, null);
			recovered = true;
		}
		catch (recoveryError:Dynamic)
		{
			writeRenderRecoveryLog("Vulkan render context recovery failed #" + renderRecoveryCount, recoveryError);
		}
		renderRecoveryInProgress = false;
		return recovered;
	}

	private static function isRecoverableVulkanRenderFailure(message:String):Bool
	{
		if (message == null || message.indexOf("Graphaxe Vulkan") < 0)
		{
			return false;
		}
		if (message.indexOf("does not yet implement") >= 0
			|| message.indexOf("does not have a SPIR-V") >= 0
			|| message.indexOf("requires") >= 0
			|| message.indexOf("exceeds") >= 0
			|| message.indexOf("unsupported") >= 0
			|| message.indexOf("cannot sample") >= 0)
		{
			return false;
		}
		return message.indexOf("failed") >= 0
			|| message.indexOf("was called outside an active frame") >= 0
			|| message.indexOf("tried to begin") >= 0
			|| message.indexOf("cannot submit") >= 0;
	}

	private static function writeRenderRecoveryLog(message:String, error:Dynamic):Void
	{
		#if sys
		try
		{
			var details = message;
			if (error != null)
			{
				details += "\n" + Std.string(error);
				var stack = haxe.CallStack.exceptionStack();
				if (stack != null && stack.length > 0)
				{
					details += "\n" + haxe.CallStack.toString(stack);
				}
			}
			var output = sys.io.File.append("graphaxe-render-recovery.log", false);
			output.writeString("[" + Date.now().toString() + "]\n" + details + "\n\n");
			output.close();
		}
		catch (_:Dynamic) {}
		#end
	}

	/** @return The draw call count from the last completed render. */
	public function getDrawCallCount():Int
	{
		if (disposed || lastRenderStats == null) return 0;
		return lastRenderStats.drawCalls;
	}

	/** @return Number of Vulkan render-context recoveries performed by this runtime. */
	public function getRenderRecoveryCount():Int
	{
		return renderRecoveryCount;
	}

	/** @return The detected GPU backend. */
	public function getGPUBackend():GPUBackend
	{
		if (disposed || context == null) return GPUBackend.UNKNOWN;
		return context.getGPUBackend();
	}

	/** @return Maximum number of textures Graphaxe can bind in a single batch. */
	public function getMaxBatchTextureSlots():Int
	{
		if (disposed || contextLost || context == null) return 1;
		return context.getMaxBatchTextureSlots();
	}

	/** @return Maximum texture slot count allowed by the resolved graphics profile. */
	public function getProfileTextureSlotCap():Int
	{
		if (disposed || contextLost || context == null) return 1;
		return context.getProfileTextureSlotCap();
	}

	/** @return Maximum supported texture edge size, or `-1` when unavailable. */
	public function getMaxTextureSize():Int
	{
		if (disposed || contextLost || context == null) return -1;
		return context.getMaxTextureSize();
	}

	/** @return Texture slot count reported directly by the host backend. */
	public function getReportedTextureSlots():Int
	{
		if (disposed || contextLost || context == null) return 1;
		return context.getReportedTextureSlots();
	}

	/** Forces Graphaxe to probe and cache renderer capability summaries. */
	public function primeGraphicsCapabilities():Void
	{
		if (disposed || faulted || contextLost || context == null || graphicsCapabilitiesPrimed) return;
		context.getMaxTextureSize();
		context.getMaxBatchTextureSlots();
		context.getReportedTextureSlots();
		context.getGraphicsProfileSummary();
		context.supportsTextureArrays();
		context.getTextureArraySupportReason();
		graphicsCapabilitiesPrimed = true;
	}

	/** @return `true` when the active renderer supports texture arrays. */
	public function supportsTextureArrays():Bool
	{
		if (disposed || faulted || contextLost || context == null) return false;
		return context.supportsTextureArrays();
	}

	/**
	 * Checks whether a packed texture family is usable on the active renderer.
	 *
	 * @param family Packed texture family to probe.
	 * @return `true` when the family is supported, or when the family is `RAW`.
	 */
	public function supportsPackedTextureFamily(family:PackedTextureVariantFamily):Bool
	{
		if (family == null || family == PackedTextureVariantFamily.RAW) return true;
		if (disposed || faulted || contextLost || context == null) return false;
		return context.supportsPackedTextureFamily(family);
	}

	/** @return `true` when particle instancing is supported. */
	public function supportsParticleInstancing():Bool
	{
		if (disposed || faulted || contextLost || context == null) return false;
		return context.supportsParticleInstancing();
	}

	/** @return The hardware profile detected from the live renderer. */
	public function getDetectedGraphicsProfile():GraphicsProfile
	{
		if (disposed || faulted || contextLost || context == null) return GraphicsProfile.BASELINE_CONSTRAINED;
		return context.getDetectedGraphicsProfile();
	}

	/** @return A short human-readable graphics profile summary. */
	public function getGraphicsProfileSummary():String
	{
		if (disposed || faulted || contextLost || context == null) return "profile unavailable";
		return context.getGraphicsProfileSummary();
	}

	/** @return The resolved graphics profile currently enforced by Graphaxe. */
	public function getResolvedGraphicsProfile():GraphicsProfile
	{
		if (disposed || faulted || contextLost || context == null) return GraphicsProfile.BASELINE_CONSTRAINED;
		return context.getResolvedGraphicsProfile();
	}

	/** @return Why texture arrays are or are not available on the active renderer. */
	public function getTextureArraySupportReason():String
	{
		if (disposed || faulted || contextLost || context == null) return "context unavailable";
		return context.getTextureArraySupportReason();
	}

	/** @return Approximate system memory use reported by the host platform. */
	public function getSystemMemoryBytes():Float
	{
		return System.getSystemMemoryBytes();
	}

	/**
	 * @return The GPU memory this process uses, as the operating system counts it (every texture, buffer, render target
	 * and driver allocation, on Windows), else the render context's texture ledger (an estimate of the textures alone,
	 * reported with `advanced_stats` or `vram_stats`), or `-1` when neither is available. The ledger stays the
	 * per-texture breakdown (`getTextureMemoryStats`).
	 */
	public function getVideoMemoryBytes():Float
	{
		if (disposed || faulted || contextLost || context == null) return -1.0;
		var measured = gx.system._internal.GpuMemory.totalBytes();
		return measured >= 0 ? measured : context.getVideoMemoryBytes();
	}

	/**
	 * @return The render context's texture memory ledger (2D, array and render-target bytes, peak, staging and decoder
	 * reservations), or `null` when the context keeps none or is unavailable.
	 */
	public function getTextureMemoryStats():Null<gx.rendering.TextureMemoryStats>
	{
		if (disposed || faulted || contextLost || context == null) return null;
		var ledger = Std.downcast(cast context, gx.rendering.ITextureMemoryContext);
		return ledger != null ? ledger.getTextureMemoryStats() : null;
	}

	/** @return Last-frame single-texture batch draw call count. */
	public function getSingleTextureBatchDrawCallCount():Int
	{
		if (disposed || lastRenderStats == null) return 0;
		return lastRenderStats.rendererMetrics.singleTextureBatchDrawCalls;
	}

	/** @return Last-frame multi-texture batch draw call count. */
	public function getMultiTextureBatchDrawCallCount():Int
	{
		if (disposed || lastRenderStats == null) return 0;
		return lastRenderStats.rendererMetrics.multiTextureBatchDrawCalls;
	}

	/** @return Last-frame array-texture batch draw call count. */
	public function getArrayTextureBatchDrawCallCount():Int
	{
		if (disposed || lastRenderStats == null) return 0;
		return lastRenderStats.rendererMetrics.arrayTextureBatchDrawCalls;
	}

	/** @return Last-frame direct fast-quad draw call count. */
	public function getFastQuadDrawCallCount():Int
	{
		if (disposed || lastRenderStats == null) return 0;
		return lastRenderStats.rendererMetrics.fastQuadDrawCalls;
	}

	/** @return Last-frame standalone textured-quad draw call count. */
	public function getTexturedQuadDrawCallCount():Int
	{
		if (disposed || lastRenderStats == null) return 0;
		return lastRenderStats.rendererMetrics.texturedQuadDrawCalls;
	}

	/** @return Last-frame total mesh-batch draw call count. */
	public function getMeshBatchDrawCallCount():Int
	{
		if (disposed || lastRenderStats == null) return 0;
		return lastRenderStats.rendererMetrics.meshBatchDrawCalls;
	}

	/** Why each draw of the last frame was a draw of its own: `trace(runtime.getBatchEnds())` shows `clip_rect 6, blend_mode 2, frame_end 1`. */
	public function getBatchEnds():BatchEnds
	{
		return lastRenderStats.batchEnds;
	}

	/** @return Last-frame automatic batch splits caused by differing multi-batch priorities. */
	public function getMultiBatchPrioritySplitCount():Int
	{
		if (disposed || lastRenderStats == null) return 0;
		return lastRenderStats.rendererMetrics.multiBatchPrioritySplitCount;
	}

	/** @return Last-frame draw calls replayed from retained-frame capture. */
	public function getRetainedReplayDrawCallCount():Int
	{
		if (disposed || lastRenderStats == null) return 0;
		return lastRenderStats.rendererMetrics.retainedReplayDrawCalls;
	}

	#if telemetry
	/** @return Number of telemetry frame events emitted since this runtime booted. */
	public function getRenderTelemetryFrameIndex():Int
	{
		return telemetryHooks.getFrameIndex();
	}
	#end

	/** @return Last-frame advanced blend pass count. */
	public function getAdvancedBlendPassCount():Int
	{
		#if !advanced_stats
		return 0;
		#else
		if (disposed || lastRenderStats == null) return 0;
		return lastRenderStats.rendererMetrics.advancedBlendPassCount;
		#end
	}

	/** @return Last-frame advanced blend backdrop copy count. */
	public function getAdvancedBlendBackdropCopyCount():Int
	{
		#if !advanced_stats
		return 0;
		#else
		if (disposed || lastRenderStats == null) return 0;
		return lastRenderStats.rendererMetrics.advancedBlendBackdropCopyCount;
		#end
	}

	/** @return Time spent compositing advanced blend passes in microseconds. */
	public function getAdvancedBlendCompositeUs():Float
	{
		#if !advanced_stats
		return 0.0;
		#else
		if (disposed || lastRenderStats == null) return 0.0;
		return lastRenderStats.rendererMetrics.advancedBlendCompositeUs;
		#end
	}

	/**
	 * Dispatches a keyboard event into the stage tree.
	 *
	 * @param keyCode Host key code.
	 * @param isDown `true` for key-down, `false` for key-up.
	 * @param shiftKey Whether Shift is pressed.
	 * @param ctrlKey Whether Control is pressed.
	 * @param altKey Whether Alt is pressed.
	 * @param commandKey Whether Command or Meta is pressed.
	 */
	public function handleKey(keyCode:Int, isDown:Bool, shiftKey:Bool = false, ctrlKey:Bool = false, altKey:Bool = false, commandKey:Bool = false):KeyboardEvent
	{
		if (disposed || faulted) return null;
		noteInput();
		updateModifierState(shiftKey, ctrlKey, altKey, commandKey);
		pointerProcessor.setModifierState(shiftKey, ctrlKey, altKey, commandKey);
		var keyboardEvent = new KeyboardEvent(isDown ? KeyboardEvent.KEY_DOWN : KeyboardEvent.KEY_UP, keyCode, shiftKey, ctrlKey, altKey, commandKey);
		var focusedObject = stage != null ? stage.focus : null;

		if (focusedObject != null)
		{
			focusedObject.dispatchBubbleEvent(keyboardEvent);
		}
		else if (root != null)
		{
			root.dispatchBubbleEvent(keyboardEvent);
		}
		else
		{
			stage.dispatchEvent(keyboardEvent);
		}

		if (isDown && keyCode == 9 && !keyboardEvent.defaultPrevented)
		{
			if (moveFocus(!shiftKey))
			{
				keyboardEvent.preventDefault();
			}
		}
		return keyboardEvent;
	}

	/** Invalidates the current render context and its cached capabilities. */
	public function invalidateContext():Void
	{
		if (disposed || faulted || contextLost) return;
		finalizePendingRenderTextureBundle();
		context.flushCommands();
		graphicsCapabilitiesPrimed = false;
		dispatchEvent(new Event(Event.CONTEXT_INVALIDATING));
		context.invalidate();
		painter.invalidateRetainedScene();
	}

	/** Called by a host after graphics loss. Do not flush commands into a lost context. */
	public function suspendContext():Void {
		if (disposed || faulted || contextLost) return;
		contextLost = true;
		pendingRenderTextureBundleRestore = false;
		renderTextureBundleStack.resize(0);
		painter.abandonContextState();
		graphicsCapabilitiesPrimed = false;
		try {
			dispatchEvent(new Event(Event.CONTEXT_LOST));
			contextAbandoned = Std.isOfType(context, gx.rendering.IContextLossContext)
				&& (cast context:gx.rendering.IContextLossContext).abandonContext();
		} catch(error:Dynamic) {
			contextLossCleanupFailed=true;
			throw error;
		}
	}

	/** Called only after the host has made the restored context current. */
	public function restoreContext():Void {
		if (disposed || faulted) return;
		if(contextLossCleanupFailed)throw new gx.errors.StateError("Cannot restore after graphics-loss cleanup failed.");
		if (!contextAbandoned) {
			// The old command/scope state was discarded at loss; do not flush it here.
			graphicsCapabilitiesPrimed = false;
			context.invalidate();
			painter.invalidateRetainedScene();
		}
		contextAbandoned = false;
		contextLost = false;
		requestPresent();
		primeGraphicsCapabilities();
	}

	/** True while a frame or offscreen scope owns rendering state. Resource policy must defer mutation then. */
	public function isRenderScopeActive():Bool { return !contextLost && context != null && context.isFrameActive(); }

	/** Invalidates only the context's render-state cache. */
	public function invalidateRenderStateCache():Void
	{
		if (disposed || faulted || context == null) return;
		context.invalidateRenderStateCache();
	}

	/** Ensures a texture is uploaded for external GPU rendering and returns its native handle. */
	@:dox(hide)
	public function prepareTexture(texture:Texture):TextureHandle
	{
		if (disposed || faulted || contextLost || context == null || texture == null) return null;
		finalizePendingRenderTextureBundle();
		context.flushCommands();
		return context.prepareTexture(texture);
	}
	/** Optional raw GL indexed-instancing transport for an external renderer. */
	@:dox(hide)
	public function getGLInstancingContext():gx.rendering.IGLInstancingContext {
		return !disposed && !faulted && !contextLost && Std.isOfType(context,gx.rendering.IGLInstancingContext) ? cast context : null;
	}
	/** Query-free state handoff for cooperating RenderView callbacks; null on unsupported backends. */
	public function getGLManagedDrawContext():gx.rendering.IGLManagedDrawContext {
		return !disposed && !faulted && !contextLost && Std.isOfType(context,gx.rendering.IGLManagedDrawContext) ? cast context : null;
	}
	/** Optional allocation-free invalidation signal for external resource caches.
	 * Compare both adapter identity and generation. No preparation or recovery policy.
	 */
	public function getTextureGenerationContext():gx.rendering.ITextureGenerationContext {
		return !disposed && !faulted && !contextLost && Std.isOfType(context,gx.rendering.ITextureGenerationContext) ? cast context : null;
	}
	/** Explicit draw-local placement/array transport. Does not change legacy raw prepareTexture.
	 * Passing a scratch binding avoids allocation. Source usage is reported, but no batching
	 * pressure is invented: an external renderer must separately describe a real compatible run.
	 */
	@:dox(hide)
	public function prepareTextureBinding(texture:Texture,?binding:gx.rendering.TextureBinding,allowArrays:Bool=false,allowRegions:Bool=false,repeat:Bool=false):gx.rendering.TextureBinding {
		if(binding==null)binding=new gx.rendering.TextureBinding();
		if(disposed || faulted || contextLost || context==null || texture==null || texture.data==null || texture.data.disposed)return binding.resolve(null);
		finalizePendingRenderTextureBundle();context.flushCommands();
		if(painter.textureUsageObserver!=null)painter.textureUsageObserver.observeTexture(texture);
		// An observer or pending-bundle finalization may invalidate the source. Resolve
		// only after these callbacks, never prepare a previously captured stale placement.
		var arrays=allowArrays && Std.isOfType(context,gx.rendering.ITextureArrayBindingContext) && context.supportsTextureArrays();
		binding.resolve(texture,arrays,allowRegions,repeat);
		if(binding.backing==null)return binding;
		binding.handle=binding.arrayLayer>=0
			? (cast context:gx.rendering.ITextureArrayBindingContext).prepareTextureArrayBinding(binding.backing.data.arrayFamily,binding.arrayLayer)
			: context.prepareTexture(binding.backing);
		return binding;
	}

	/**
	 * Clears the currently bound render target.
	 *
	 * @param clearColor Clear color in `0xRRGGBB` form.
	 * @param clearAlpha Clear alpha.
	 * @param includeDepthStencil Whether depth and stencil attachments should also be cleared.
	 * @param premultiplyColor Whether the clear color should be premultiplied before upload.
	 */
	public function clearCurrentRenderTarget(clearColor:Int = 0x000000, clearAlpha:Float = 0.0, includeDepthStencil:Bool = true,
			premultiplyColor:Bool = false):Void
	{
		if (disposed || faulted || contextLost || context == null) return;
		context.clearCurrentRenderTarget(clearColor, clearAlpha, includeDepthStencil, premultiplyColor);
	}

	/** Disposes runtime-owned resources and tears down the stage tree. */
	public function dispose():Void
	{
		if (disposed) return;
		cancelPointers();
		if (renderTextureBundleStack.length > 0)
		{
			painter.endTargetBundle(context);
			renderTextureBundleStack.resize(0);
		}
		else if (pendingRenderTextureBundleRestore)
		{
			painter.finalizeTargetBundle(context);
			pendingRenderTextureBundleRestore = false;
		}
		if (context != null)
		{
			context.flushCommands();
		}
		if (!contextLost) dispatchEvent(new Event(Event.CONTEXT_INVALIDATING));
		if (textureUploadQueue != null) { textureUploadQueue.dispose(); textureUploadQueue = null; }
		#if telemetry
		telemetryHooks.close(this);
		#end
		disposed = true;
		if (stage != null)
		{
			stage.removeChildren(0, -1, true);
			stage.graphaxeRuntime = null;
		}
		if (audio != null && ownsAudio) audio.dispose();
		FragmentFilter.trimScratchPools(this, true);
		releaseAntialiasResources();
		if (fxaaFilter != null) fxaaFilter.dispose();
		if (smaaFilter != null) smaaFilter.dispose();
		root = null;
		if (assets != null) assets.dispose();
		if (scheduler != null) scheduler.dispose();
		if (juggler != null) juggler.purge();
		if (pointerProcessor != null) pointerProcessor.dispose();
		antialiasStatsScratch = null;
		fxaaFilter = null;
		pointerProcessor = null;
		smaaFilter = null;
		touchProcessor = null;
		windowValue = null;
		if (current == this) current = null;
	}

	@:allow(gx.runtime.Window)
	private static inline function __setCurrentRuntime(value:GraphaxeRuntime):Void
	{
		current = value;
	}

	@:allow(gx.runtime.Window)
	private inline function __setWindow(value:Window):Void
	{
		windowValue = value;
	}

	@:allow(gx.compat.openfl.GraphaxeView)
	@:allow(gx._internal.lime.GraphaxeApplication)
	@:allow(gx.runtime.Window)
	private inline function __setMainLoopSettingsApplier(value:Void->Void):Void
	{
		mainLoopSettingsApplier = value;
	}

	private inline function syncMainLoopMetrics():Void
	{
		var settings = getResolvedMainLoopSettings();
		updateMetricsEnabled = settings.frameMetricsMode == FrameMetricsMode.FULL;
	}

	private inline function markRenderTextureContentUpdated(texture:RenderTexture):Void
	{
		if (texture == null || texture.data == null) return;
		texture.data.__markContentUpdated();
	}

	private inline function notifyMainLoopSettingsChanged():Void
	{
		syncMainLoopMetrics();
		if (mainLoopSettingsApplier != null) mainLoopSettingsApplier();
	}

	private inline function getResolvedMainLoopSettings():MainLoopSettings
	{
		if (config == null)
		{
			config = new GraphaxeConfig();
		}
		if (config.mainLoop == null)
		{
			config.mainLoop = new MainLoopSettings();
		}
		return config.mainLoop;
	}

	private inline function get_mainLoop():MainLoopSettings
	{
		return getResolvedMainLoopSettings().clone();
	}

	private function set_mainLoop(value:MainLoopSettings):MainLoopSettings
	{
		getResolvedMainLoopSettings().copyFrom(value != null ? value : new MainLoopSettings());
		notifyMainLoopSettingsChanged();
		return getResolvedMainLoopSettings().clone();
	}

	private inline function get_mainLoopMode():MainLoopMode
	{
		return getResolvedMainLoopSettings().mode;
	}

	private function set_mainLoopMode(value:MainLoopMode):MainLoopMode
	{
		var resolved = MainLoopMode.normalize(value);
		var settings = getResolvedMainLoopSettings();
		if (settings.mode == resolved) return resolved;
		settings.mode = resolved;
		notifyMainLoopSettingsChanged();
		return resolved;
	}

	private inline function get_mainLoopProfile():MainLoopProfile
	{
		return getResolvedMainLoopSettings().profile;
	}

	private function set_mainLoopProfile(value:MainLoopProfile):MainLoopProfile
	{
		var resolved = MainLoopProfile.isValid(value) ? value : MainLoopProfile.BALANCED;
		var settings = getResolvedMainLoopSettings();
		if (settings.profile == resolved) return resolved;
		settings.profile = resolved;
		notifyMainLoopSettingsChanged();
		return resolved;
	}

	private inline function get_targetFrameRate():Float
	{
		return getResolvedMainLoopSettings().targetFrameRate;
	}

	private function set_targetFrameRate(value:Float):Float
	{
		var resolved = value > 0.0 ? value : MainLoopSettings.INHERIT_TARGET_FRAME_RATE;
		var settings = getResolvedMainLoopSettings();
		if (settings.targetFrameRate == resolved) return resolved;
		settings.targetFrameRate = resolved;
		notifyMainLoopSettingsChanged();
		return resolved;
	}

	private inline function get_vsyncMode():VSyncMode
	{
		return getResolvedMainLoopSettings().vsyncMode;
	}

	private function set_vsyncMode(value:VSyncMode):VSyncMode
	{
		var resolved = VSyncMode.isValid(value) ? value : VSyncMode.OFF;
		var settings = getResolvedMainLoopSettings();
		if (settings.vsyncMode == resolved) return resolved;
		settings.vsyncMode = resolved;
		notifyMainLoopSettingsChanged();
		return resolved;
	}

	private inline function get_frameMetricsMode():FrameMetricsMode
	{
		return getResolvedMainLoopSettings().frameMetricsMode;
	}

	private function set_frameMetricsMode(value:FrameMetricsMode):FrameMetricsMode
	{
		var resolved = FrameMetricsMode.isValid(value) ? value : FrameMetricsMode.RENDER;
		var settings = getResolvedMainLoopSettings();
		if (settings.frameMetricsMode == resolved) return resolved;
		settings.frameMetricsMode = resolved;
		notifyMainLoopSettingsChanged();
		return resolved;
	}

	private static inline function nowUs():Float
	{
		return TimeTools.nowMicroseconds();
	}

	private inline function finalizePendingRenderTextureBundle():Void
	{
		if (!pendingRenderTextureBundleRestore) return;
		painter.finalizeTargetBundle(context);
		pendingRenderTextureBundleRestore = false;
	}

	private inline function getActiveRenderTextureBundleFrame():RenderTextureBundleFrame
	{
		return renderTextureBundleStack.length > 0 ? renderTextureBundleStack[renderTextureBundleStack.length - 1] : null;
	}

	private inline function getRenderTextureBundleDrawCallDelta(frame:RenderTextureBundleFrame):Int
	{
		if (frame == null) return 0;
		return getDrawCallDelta(frame.drawCallsBefore);
	}

	private inline function getDrawCallDelta(beforeDrawCalls:Int):Int
	{
		var currentDrawCalls = context.getDrawCallCount();
		return currentDrawCalls >= beforeDrawCalls ? currentDrawCalls - beforeDrawCalls : currentDrawCalls;
	}

	private function resolvePointerTarget():DisplayObject
	{
		if (stage == null || !mouseInStage) return stage;
		var target = stage.hitTest(mouseGlobalX, mouseGlobalY);
		return target != null ? target : stage;
	}

	private function focusNearestControlAt(stageX:Float, stageY:Float):Void
	{
		if (stage == null) return;
		var target = stage.hitTest(stageX, stageY);
		var resolvedFocusTarget = resolveFocusableTarget(target);
		if (resolvedFocusTarget != null)
		{
			stage.focus = resolvedFocusTarget;
			return;
		}

		// Clicking outside a focusable control should release any focused control so
		// keyboard input falls back to the scene/root instead of a stale UI target.
		if (stage.focus != null) stage.focus = null;
	}

	private function moveFocus(forward:Bool):Bool
	{
		if (stage == null) return false;
		var targets:Array<DisplayObject> = [];
		collectFocusableTargets(stage, targets);
		if (targets.length == 0) return false;

		var currentTarget = resolveFocusableTarget(stage.focus);
		var index = currentTarget != null ? targets.indexOf(currentTarget) : -1;
		if (index < 0)
		{
			stage.focus = forward ? targets[0] : targets[targets.length - 1];
		}
		else
		{
			var nextIndex = (index + (forward ? 1 : -1) + targets.length) % targets.length;
			stage.focus = targets[nextIndex];
		}
		return true;
	}

	private function collectFocusableTargets(target:DisplayObject, out:Array<DisplayObject>):Void
	{
		if (target == null) return;
		if (isFocusableTarget(target))
		{
			out.push(target);
		}

		var container:DisplayObjectContainer = Std.downcast(target, DisplayObjectContainer);
		if (container == null) return;
		for (index in 0...container.numChildren)
		{
			collectFocusableTargets(container.getChildAt(index), out);
		}
	}

	private function resolveFocusableTarget(target:DisplayObject):DisplayObject
	{
		var current = target;
		while (current != null)
		{
			if (isFocusableTarget(current))
			{
				return current;
			}
			current = current.parent;
		}
		return null;
	}

	private function isFocusableTarget(target:DisplayObject):Bool
	{
		var focusable:IFocusable = Std.isOfType(target, IFocusable) ? cast target : null;
		return focusable != null && isFocusableDisplayObject(target, focusable);
	}

	private function isFocusableDisplayObject(target:DisplayObject, focusable:IFocusable):Bool
	{
		if (target == null || focusable == null || !focusable.canReceiveFocus() || !target.visible || !target.interactive || target.stage != stage)
		{
			return false;
		}

		var current:DisplayObject = target;
		while (current != null)
		{
			if (!current.visible || !current.interactive) return false;
			current = current.parent;
		}

		return true;
	}

	private inline function updateModifierState(shift:Bool, ctrl:Bool, alt:Bool, command:Bool):Void
	{
		shiftKeyDown = shift;
		ctrlKeyDown = ctrl;
		altKeyDown = alt;
		commandKeyDown = command;
	}

	private inline function resolveContentScaleFactor(width:Int, height:Int, pixelRatio:Float):Float
	{
		if (config == null) return pixelRatio > 0.0 ? pixelRatio : 1.0;

		var scaleX = config.stageWidth > 0 ? width / config.stageWidth : 0.0;
		var scaleY = config.stageHeight > 0 ? height / config.stageHeight : 0.0;
		var resolved = scaleX > 0.0 && scaleY > 0.0 ? Math.min(scaleX, scaleY) : (scaleX > 0.0 ? scaleX : scaleY);
		if (resolved <= 0.0) resolved = pixelRatio > 0.0 ? pixelRatio : 1.0;
		return resolved;
	}

	private function applyThemeRecursive(target:DisplayObject):Void
	{
		if (target == null) return;

		var control:Control = Std.downcast(target, Control);
		if (control != null)
		{
			control.__refreshCurrentTheme(true);
		}

		var container:DisplayObjectContainer = Std.downcast(target, DisplayObjectContainer);
		if (container == null) return;
		for (index in 0...container.numChildren)
		{
			applyThemeRecursive(container.getChildAt(index));
		}
	}

}

private class RenderTextureBundleFrame
{
	public var drawCallsBefore(default, null):Int;
	public var interop(default, null):Bool;
	public var texture(default, null):RenderTexture;

	public function new(texture:RenderTexture, drawCallsBefore:Int, interop:Bool)
	{
		this.texture = texture;
		this.drawCallsBefore = drawCallsBefore;
		this.interop = interop;
	}
}
