package gx.rendering;
import gx.display.BlendMode;
import gx.display.Canvas;
import gx.display.DisplayObjectContainer;
import gx.display.DisplayObject;
import gx.display.Mesh;
import gx.display.MeshBatch;
import gx.display.RenderView;
import gx.display.Sprite;
import gx.display.Stage;
import gx.display.TileMap;
import gx.display.TileMapView;
import gx.display._internal.BackdropCompositeFilter;
import gx.display._internal.BackdropPresentFilter;
import gx.filters.BackdropBlurFilter;
import gx.filters.FragmentFilter;
import gx.math.Matrix;
import gx.math.Point;
import gx.math.Rectangle;
import gx.rendering.Projection3D;
import gx.runtime.GraphaxeRuntime;
import gx.runtime.Viewport;
import gx.textures.RenderTexture;
import gx.textures.Texture;
import gx.utils.TimeTools;
import gx.video.Video;
import gx.rendering.Material;
import gx.rendering._internal.DrawView;
import gx.rendering._internal.NativeCut;

@:dox(hide)
class Painter
{

	public var stats(default, null):RenderStats;
	/** Coarse runtime sampling only; cumulative end-frame wall time, including nested passes. */
	public var frameEndTimingEnabled:Bool=false;
	public var frameEndSeconds(default,null):Float=0;
	@:allow(gx.runtime.GraphaxeRuntime)
	private function finishContextFrame(context:RenderContext):Void {
		if(!frameEndTimingEnabled){context.endFrame();return;}
		var start=TimeTools.nowSeconds();context.endFrame();frameEndSeconds+=TimeTools.nowSeconds()-start;
	}
	/** Optional higher-level resource observer. Unset in standalone GX. */
	public var textureUsageObserver(default, set):ITextureUsageObserver;

	private function set_textureUsageObserver(value:ITextureUsageObserver):ITextureUsageObserver {
		textureUsageObserver = value;
		batchProcessor.textureUsageObserver = value;
		return value;
	}

	/** Rebuilds bindings after a residency change without discarding glyph geometry. */
	public function invalidateRetainedScene():Void { lastRenderedSceneRevision = -1; keptFrameStale = true; }
	/** Discard unfinished CPU draw state after host loss; never submit or restore old GL scopes. */
	public function abandonContextState():Void {
		batchProcessor.reset();
		resetInlineTargetState();
		inlineTargetFinalizeInterop = false;
		invalidateRetainedScene();
	}

	private var batchProcessor:BatchProcessor;
	private var inlineTargetActive:Bool = false;
	private var inlineTargetClearAlpha:Float = 0.0;
	private var inlineTargetClearColor:Int = 0;
	private var inlineTargetClearDepthStencil:Bool = false;
	private var inlineTargetClearPending:Bool = false;
	private var inlineTargetClearPremultiplied:Bool = false;
	private var inlineTargetInterop:Bool = false;
	private var inlineTargetFinalizeInterop:Bool = false;
	private var inlineTargetHeight:Int = 0;
	private var inlineTargetWidth:Int = 0;
	private var lastRenderedHostTransform:Matrix;
	private var lastRenderedSceneRevision:Int = -1;
	/** `Texture.__moves` as the last frame was drawn. */
	private var lastRenderedTextureMoves:Int = 0;
	/** The frame the context has kept is out of date, though the scene is not: it must be kept anew before it is drawn again. */
	private var keptFrameStale:Bool = false;
	private var lastRenderedViewport:Viewport;
	private var matrixStack:Array<Matrix>;
	private var offscreenViewport:Viewport;
	private var pointStack:Array<Point>;
	private var projectionStack:Array<Projection3D>;
	private var rectStack:Array<Rectangle>;
	private var activeViewport:Viewport;
	private var currentViewRect:Rectangle;
	/** What can be seen of the target being drawn into, and under it of each target and clip rectangle that one is drawn for. */
	private var views:Array<DrawView>;
	private var view:DrawView;
	private var viewDepth:Int = 0;
	/** Whether objects off the target, or clipped away, are left out: what is seen is the same either way. */
	public var skipsUnseen:Bool = true;
	private var frameViewport:Viewport;
	private var renderViewViewport:Viewport;
	#if telemetry
	private var telemetryCapture:RenderTelemetryCapture;
	private var telemetryDetailCaptureEnabled:Bool = false;
	#end
	#if !disable_advanced_compositing
	private var compositeFilter:BackdropCompositeFilter;
	#end
	/** Draws a processed backdrop back under its object; made when the first backdrop filter is drawn. */
	private var backdropPresenter:BackdropPresentFilter;
	/** Scales a backdrop copy down for a filter that runs at less than full resolution. */
	private var backdropDownsample:FragmentFilter;
	#if advanced_stats
	private var advancedBlendPassCount:Int = 0;
	private var advancedBlendBackdropCopyCount:Int = 0;
	private var advancedBlendCompositeUs:Float = 0.0;
	#end
	private var ignoredCompositeRoot:DisplayObject = null;
	private var tempBounds:Rectangle;
	private var tempMaskBounds:Rectangle;
	/** How each mask that is open cuts, and the mask it has itself, which is open under it. The last one is on top. */
	private var maskWays:Array<MaskWay> = [];
	private var masksOfMasks:Array<DisplayObject> = [];
	/** The masks whose shape is being drawn: one of them isn't a mask of what is in it, so that those that mask each other come to an end. */
	private var masksInHand:Array<DisplayObject> = [];
	/** Where a part of a mask that has a mask of its own is drawn first; made for the first of them. */
	private var maskTextures:FragmentFilter;
	/** Whose textures a mask can be drawn into, or null if there is none to be had. */
	private var maskRuntime:GraphaxeRuntime;
	/** What was being drawn when a target was opened in the middle of it, the outermost first. The first `outerDrawCount` are in use. */
	private var outerDraws:Array<OuterDraw> = [];
	private var outerDrawCount:Int = 0;
	/** The runtime this draws for, if it is one's own. */
	private final runtime:GraphaxeRuntime;
	private var filterBoundsScratch:Rectangle;
	private var filterReachScratch:Rectangle;
	private var filterTargetScratch:Rectangle;
	private var filterCoverScratch:Rectangle;
	private var filterMatrixScratch:Matrix;

	public function new(?runtime:GraphaxeRuntime)
	{
		this.runtime = runtime;
		stats = new RenderStats();
		batchProcessor = new BatchProcessor();
		lastRenderedHostTransform = new Matrix();
		lastRenderedViewport = new Viewport();
		matrixStack = [];
		offscreenViewport = new Viewport();
		pointStack = [];
		projectionStack = [];
		rectStack = [];
		activeViewport = new Viewport();
		currentViewRect = new Rectangle();
		views = [view = new DrawView()];
		frameViewport = new Viewport();
		renderViewViewport = new Viewport();
		tempBounds = new Rectangle();
		tempMaskBounds = new Rectangle();
		filterBoundsScratch = new Rectangle();
		filterReachScratch = new Rectangle();
		filterTargetScratch = new Rectangle();
		filterCoverScratch = new Rectangle();
		filterMatrixScratch = new Matrix();
		#if telemetry
		telemetryCapture = new RenderTelemetryCapture();
		#end
		#if !disable_advanced_compositing
		compositeFilter = new BackdropCompositeFilter();
		#end
	}

	public function render(stage:Stage, context:RenderContext, viewport:Viewport, hostTransform:Matrix, clearColor:Int, clearAlpha:Float, clear:Bool,
			allowRetainedReuse:Bool = true):RenderStats
	{
		if (textureUsageObserver != null) textureUsageObserver.beforeRender(context);
		stats.reset();
		#if telemetry
		beginTelemetryFrame();
		#end
		#if advanced_stats
		resetAdvancedBlendMetrics();
		#end
		var sceneRevision = stage.__consumeRenderRevision();
		if (Texture.__moves != lastRenderedTextureMoves)
		{
			// What it kept is drawn from where the textures were
			lastRenderedTextureMoves = Texture.__moves;
			invalidateRetainedScene();
		}
		var repeatedFrame = allowRetainedReuse && canReuseScene(sceneRevision, viewport, hostTransform);
		setView(viewport.width, viewport.height);
		copyViewport(frameViewport, viewport);
		copyViewport(activeViewport, viewport);
		var beginFrameUs = 0.0;
		#if benchmark_phase_metrics
		var beginFrameStartUs = nowUs();
		context.beginFrame(viewport, hostTransform, clearColor, clearAlpha, clear, null);
		beginFrameUs = nowUs() - beginFrameStartUs;
		#else
		context.beginFrame(viewport, hostTransform, clearColor, clearAlpha, clear, null);
		#end
		var sceneBuildStartUs = nowUs();

		if (repeatedFrame && !keptFrameStale && context.hasRetainedFrame(sceneRevision))
		{
			if (textureUsageObserver != null) textureUsageObserver.replayRetainedFrame();
			context.replayRetainedFrame(sceneRevision);
		}
		else
		{
			if (repeatedFrame)
			{
				context.beginRetainedFrameCapture(sceneRevision);
				keptFrameStale = false;
			}

			batchProcessor.beginFrameMetrics();
			batchProcessor.reset();
			drawStageChildren(stage, context, hostTransform);
			finishFrameBatch(context);
		}
		var sceneBuildUs = nowUs() - sceneBuildStartUs;
		var endFrameUs = 0.0;
		#if benchmark_phase_metrics
		var endFrameStartUs = nowUs();
		finishContextFrame(context);
		endFrameUs = nowUs() - endFrameStartUs;
		#else
		finishContextFrame(context);
		#end
		lastRenderedSceneRevision = sceneRevision;
		lastRenderedHostTransform.copyFrom(hostTransform);
		copyViewport(lastRenderedViewport, viewport);
		stats.drawCalls = context.getDrawCallCount();
		stats.quads = context.getRenderedQuadCount();
		stats.batchEnds.addFrom(batchProcessor.ends);
		context.copyRenderPhaseMetrics(stats.rendererMetrics);
		stats.rendererMetrics.multiBatchPrioritySplitCount = batchProcessor.getMultiBatchPrioritySplitCount();
		stats.rendererMetrics.frameBeginUs = beginFrameUs;
		stats.rendererMetrics.frameEndUs = endFrameUs;
		stats.rendererMetrics.sceneBuildUs = sceneBuildUs;
		#if advanced_stats
		applyAdvancedBlendMetrics(stats.rendererMetrics);
		#end
		stats.textureUploads = context.getTextureUploadCount();
		#if telemetry
		finalizeTelemetryFrame();
		#end
		return stats;
	}

	/**
		While the stage renders into a smaller or antialiased target, the subtrees marked `nativeResolution` are left out
		and kept here with their parent's world transform and alpha, to draw over the presented result
		({@link drawDeferredNative}). Only at the scene's own level: inside a filter, cache or composite they draw as usual.
	**/
	public var deferNativeResolution:Bool = false;
	private var nestedTargetDepth:Int = 0;
	private final deferredNative:Array<DisplayObject> = [];
	private final deferredNativeMatrices:Array<Matrix> = [];
	private final deferredNativeAlphas:Array<Float> = [];
	private final deferredNativeCuts:Array<NativeCut> = [];
	/** The clip rectangles and masks that something left out is under. The first `nativeCutCount` are of this frame. */
	private final nativeCuts:Array<NativeCut> = [];
	private var nativeCutCount:Int = 0;
	/** The one that is open where the scene is being drawn, or null. */
	private var nativeCut:NativeCut;
	private final deferredSceneInverse = new Matrix();
	private final deferredSceneToHost = new Matrix();
	private final deferredNativeMatrix = new Matrix();

	private function deferNative(object:DisplayObject, parentTransform:Matrix, parentAlpha:Float):Void
	{
		var at = deferredNative.length;
		deferredNative.push(object);
		if (at >= deferredNativeMatrices.length) deferredNativeMatrices.push(new Matrix());
		var matrix = deferredNativeMatrices[at];
		if (parentTransform != null) matrix.copyFrom(parentTransform) else matrix.identity();
		deferredNativeAlphas[at] = parentAlpha;
		deferredNativeCuts[at] = nativeCut;
	}

	/** What is left out from here on is under `object`'s clip rectangle, or under `mask` if that isn't null, until `nativeCut` is what it was. */
	private function noteNativeCut(object:DisplayObject, mask:DisplayObject, world:Matrix, parentTransform:Matrix, skipOwnTransform:Bool):Void
	{
		if (nativeCutCount == nativeCuts.length) nativeCuts.push(new NativeCut());
		var cut = nativeCuts[nativeCutCount++];
		cut.under = nativeCut;
		cut.depth = nativeCut != null ? nativeCut.depth + 1 : 1;
		cut.object = object;
		cut.mask = mask;
		cut.world.copyFrom(world);
		if (parentTransform != null) cut.parent.copyFrom(parentTransform) else cut.parent.identity();
		cut.skipOwnTransform = skipOwnTransform;
		nativeCut = cut;
	}

	/** Has `cut`, and what it is under, cut what is drawn from here on, and nothing else. Those that are open already stay so. */
	private function openNativeCuts(cut:NativeCut, context:RenderContext):Void
	{
		// Down to where both are under the same
		var shared = cut;
		while (nativeCut != shared)
		{
			if (shared == null || nativeCut != null && nativeCut.depth >= shared.depth) closeNativeCut(context);
			else shared = shared.under;
		}
		openNativeCutsFrom(cut, shared, context);
	}

	private function openNativeCutsFrom(cut:NativeCut, open:NativeCut, context:RenderContext):Void
	{
		if (cut == open) return;
		openNativeCutsFrom(cut.under, open, context);
		nativeCut = cut;
		cut.hostWorld.copyFrom(deferredSceneToHost);
		cut.hostWorld.concat(cut.world);
		cut.hostParent.copyFrom(deferredSceneToHost);
		cut.hostParent.concat(cut.parent);
		if (cut.mask != null)
		{
			var outerRuntime = maskRuntime;
			maskRuntime = runtime != null ? runtime : cut.object.runtime;
			openMask(cut.mask, context, cut.hostWorld, 1, null, cut.object, cut.hostParent, cut.skipOwnTransform);
			maskRuntime = outerRuntime;
			return;
		}
		var clip = transformRectangle(cut.hostWorld, cut.object._clipRect, getRectAtDepth(0));
		cut.cuts = !cutsNothing(clip, cut.object, cut.hostParent, cut.skipOwnTransform, null);
		if (!cut.cuts) return;
		finishClipRectBarrier(context);
		context.pushClipRect(clip);
		cut.outerView = pushClippedView(clip);
	}

	private function closeNativeCut(context:RenderContext):Void
	{
		var cut = nativeCut;
		nativeCut = cut.under;
		if (cut.mask != null)
		{
			var outerRuntime = maskRuntime;
			maskRuntime = runtime != null ? runtime : cut.object.runtime;
			closeMask(cut.mask, context, cut.hostWorld, 1, null);
			maskRuntime = outerRuntime;
		}
		else if (cut.cuts)
		{
			finishClipRectBarrier(context);
			context.popClipRect();
			popView(cut.outerView);
		}
	}

	/** Forgets what was left out, and what held it. */
	private function forgetDeferredNative():Void
	{
		deferredNative.resize(0);
		deferredNativeCuts.resize(0);
		for (index in 0...nativeCutCount) nativeCuts[index].release();
		nativeCutCount = 0;
		nativeCut = null;
	}

	/**
		Draws the subtrees the scene render left out, in the order met, into the frame `context` has open: each from its
		parent's world transform in the scene's target (`sceneTransform` there), moved onto `hostTransform`, and under the
		clip rectangles and masks that it is under there. The caller has begun the frame, in `viewport`, and finishes it.
	**/
	public function drawDeferredNative(context:RenderContext, sceneTransform:Matrix, hostTransform:Matrix, viewport:Viewport):Void
	{
		if (deferredNative.length == 0) return;
		setView(viewport.width, viewport.height);
		copyViewport(activeViewport, viewport);
		deferredSceneInverse.copyFrom(sceneTransform);
		deferredSceneInverse.invert();
		// `concat` applies what it is given first
		deferredSceneToHost.copyFrom(hostTransform);
		deferredSceneToHost.concat(deferredSceneInverse);
		var was = deferNativeResolution;
		deferNativeResolution = false;
		batchProcessor.beginFrameMetrics();
		batchProcessor.reset();
		for (i in 0...deferredNative.length)
		{
			openNativeCuts(deferredNativeCuts[i], context);
			deferredNativeMatrix.copyFrom(deferredSceneToHost);
			deferredNativeMatrix.concat(deferredNativeMatrices[i]);
			drawObject(deferredNative[i], context, deferredNativeMatrix, deferredNativeAlphas[i], 0);
		}
		openNativeCuts(null, context);
		finishFrameBatch(context);
		stats.batchEnds.addFrom(batchProcessor.ends);
		deferNativeResolution = was;
		forgetDeferredNative();
	}

	public function renderToTarget(root:DisplayObject, context:RenderContext, target:RenderTarget, width:Int, height:Int, hostTransform:Matrix, alpha:Float, clearColor:Int,
			clearAlpha:Float, clear:Bool):RenderStats
	{
		stats.reset();
		#if telemetry
		beginTelemetryFrame();
		#end
		#if advanced_stats
		resetAdvancedBlendMetrics();
		#end
		offscreenViewport.x = 0;
		offscreenViewport.y = 0;
		offscreenViewport.width = width;
		offscreenViewport.height = height;
		offscreenViewport.pixelRatio = 1.0;
		setView(width, height);
		copyViewport(frameViewport, offscreenViewport);
		copyViewport(activeViewport, offscreenViewport);

		var beginFrameUs = 0.0;
		#if benchmark_phase_metrics
		var beginFrameStartUs = nowUs();
		context.beginFrame(offscreenViewport, hostTransform, clearColor, clearAlpha, clear, target);
		beginFrameUs = nowUs() - beginFrameStartUs;
		#else
		context.beginFrame(offscreenViewport, hostTransform, clearColor, clearAlpha, clear, target);
		#end
		var sceneBuildStartUs = nowUs();
		batchProcessor.beginFrameMetrics();
		batchProcessor.reset();

		if (root != null)
		{
			drawObject(root, context, hostTransform, alpha, 0);
		}

		finishFrameBatch(context);
		var sceneBuildUs = nowUs() - sceneBuildStartUs;
		var endFrameUs = 0.0;
		#if benchmark_phase_metrics
		var endFrameStartUs = nowUs();
		finishContextFrame(context);
		endFrameUs = nowUs() - endFrameStartUs;
		#else
		finishContextFrame(context);
		#end
		stats.drawCalls = context.getDrawCallCount();
		stats.quads = context.getRenderedQuadCount();
		stats.batchEnds.addFrom(batchProcessor.ends);
		context.copyRenderPhaseMetrics(stats.rendererMetrics);
		stats.rendererMetrics.multiBatchPrioritySplitCount = batchProcessor.getMultiBatchPrioritySplitCount();
		stats.rendererMetrics.frameBeginUs = beginFrameUs;
		stats.rendererMetrics.frameEndUs = endFrameUs;
		stats.rendererMetrics.sceneBuildUs = sceneBuildUs;
		#if advanced_stats
		applyAdvancedBlendMetrics(stats.rendererMetrics);
		#end
		stats.textureUploads = context.getTextureUploadCount();
		#if telemetry
		finalizeTelemetryFrame();
		#end
		return stats;
	}

	public function renderStageToTarget(stage:Stage, context:RenderContext, target:RenderTarget, width:Int, height:Int, hostTransform:Matrix, clearColor:Int, clearAlpha:Float,
			clear:Bool):RenderStats
	{
		if (textureUsageObserver != null) textureUsageObserver.beforeRender(context);
		stats.reset();
		#if telemetry
		beginTelemetryFrame();
		#end
		#if advanced_stats
		resetAdvancedBlendMetrics();
		#end
		// Of a frame that failed halfway
		if (deferNativeResolution) forgetDeferredNative();
		offscreenViewport.x = 0;
		offscreenViewport.y = 0;
		offscreenViewport.width = width;
		offscreenViewport.height = height;
		offscreenViewport.pixelRatio = 1.0;
		setView(width, height);
		copyViewport(frameViewport, offscreenViewport);
		copyViewport(activeViewport, offscreenViewport);

		var beginFrameUs = 0.0;
		#if benchmark_phase_metrics
		var beginFrameStartUs = nowUs();
		context.beginFrame(offscreenViewport, hostTransform, clearColor, clearAlpha, clear, target);
		beginFrameUs = nowUs() - beginFrameStartUs;
		#else
		context.beginFrame(offscreenViewport, hostTransform, clearColor, clearAlpha, clear, target);
		#end
		var sceneBuildStartUs = nowUs();
		batchProcessor.beginFrameMetrics();
		batchProcessor.reset();

		if (stage != null)
		{
			drawStageChildren(stage, context, hostTransform);
		}

		finishFrameBatch(context);
		var sceneBuildUs = nowUs() - sceneBuildStartUs;
		var endFrameUs = 0.0;
		#if benchmark_phase_metrics
		var endFrameStartUs = nowUs();
		finishContextFrame(context);
		endFrameUs = nowUs() - endFrameStartUs;
		#else
		finishContextFrame(context);
		#end
		stats.drawCalls = context.getDrawCallCount();
		stats.quads = context.getRenderedQuadCount();
		stats.batchEnds.addFrom(batchProcessor.ends);
		context.copyRenderPhaseMetrics(stats.rendererMetrics);
		stats.rendererMetrics.multiBatchPrioritySplitCount = batchProcessor.getMultiBatchPrioritySplitCount();
		stats.rendererMetrics.frameBeginUs = beginFrameUs;
		stats.rendererMetrics.frameEndUs = endFrameUs;
		stats.rendererMetrics.sceneBuildUs = sceneBuildUs;
		#if advanced_stats
		applyAdvancedBlendMetrics(stats.rendererMetrics);
		#end
		stats.textureUploads = context.getTextureUploadCount();
		#if telemetry
		finalizeTelemetryFrame();
		#end
		return stats;
	}

	public function renderToTargetInline(root:DisplayObject, context:RenderContext, target:RenderTarget, width:Int, height:Int, hostTransform:Matrix, alpha:Float,
			clearColor:Int, clearAlpha:Float, clear:Bool, skipOwnTransform:Bool = false):Void
	{
		flushPendingInlineTargetClear(context);
		finishOffscreenPassBatch(context);
		var previousInlineActive = inlineTargetActive;
		var previousInlineInterop = inlineTargetInterop;
		var previousFinalizeInterop = inlineTargetFinalizeInterop;
		var previousInlineWidth = inlineTargetWidth;
		var previousInlineHeight = inlineTargetHeight;
		var previousOuterDrawCount = outerDrawCount;
		var caughtError:Dynamic = null;
		var targetOpened:Bool = false;
		beginTargetBundle(context, target, width, height, clearColor, clearAlpha, clear);
		targetOpened = true;
		try
		{
			drawInlineObject(root, context, hostTransform, alpha, skipOwnTransform);
		}
		catch (error:Dynamic)
		{
			caughtError = error;
		}

		if (targetOpened)
		{
			try
			{
				endInlineTargetBundle(context);
			}
			catch (error:Dynamic)
			{
				if (caughtError == null) caughtError = error;
			}
		}

		// After an error too
		while (outerDrawCount > previousOuterDrawCount) returnToOuterDraw();
		inlineTargetActive = previousInlineActive;
		inlineTargetInterop = previousInlineInterop;
		inlineTargetFinalizeInterop = previousFinalizeInterop;
		inlineTargetWidth = previousInlineWidth;
		inlineTargetHeight = previousInlineHeight;
		if (caughtError != null) throw caughtError;
	}

	#if telemetry
	public inline function setTelemetryDetailCapture(enabled:Bool):Void
	{
		telemetryDetailCaptureEnabled = enabled;
	}
	#end

	private inline function finishFrameBatch(context:RenderContext):Void batchProcessor.finish(context, BatchEndReason.FRAME_END);
	private inline function finishOffscreenPassBatch(context:RenderContext):Void batchProcessor.finish(context, BatchEndReason.OFFSCREEN_PASS_END);
	private inline function finishStandaloneMeshBarrier(context:RenderContext):Void batchProcessor.finish(context, BatchEndReason.STANDALONE_MESH_BATCH);
	private inline function finishClipRectBarrier(context:RenderContext):Void batchProcessor.finish(context, BatchEndReason.CLIP_RECT);
	private inline function finishMaskBarrier(context:RenderContext):Void batchProcessor.finish(context, BatchEndReason.MASK_STATE);
	private inline function finishFilterCaptureBarrier(context:RenderContext):Void batchProcessor.finish(context, BatchEndReason.FILTER_CAPTURE);
	private inline function finishSourceCacheBarrier(context:RenderContext):Void batchProcessor.finish(context, BatchEndReason.SOURCE_CACHE);
	private inline function finishCompositeBarrier(context:RenderContext):Void batchProcessor.finish(context, BatchEndReason.COMPOSITE_PASS);
	private inline function finishFilterBarrier(context:RenderContext):Void batchProcessor.finish(context, BatchEndReason.FILTER_PASS);
	private inline function finishFlattenedSnapshotBarrier(context:RenderContext):Void batchProcessor.finish(context, BatchEndReason.FLATTENED_SNAPSHOT);
	private inline function finishRenderViewBarrier(context:RenderContext):Void batchProcessor.finish(context, BatchEndReason.RENDER_VIEW);
	private inline function finishVideoBarrier(context:RenderContext):Void batchProcessor.finish(context, BatchEndReason.VIDEO);

	public function beginTargetBundle(context:RenderContext, target:RenderTarget, width:Int, height:Int, clearColor:Int, clearAlpha:Float, clear:Bool, interop:Bool = false):Void
	{
		if (inlineTargetActive)
		{
			flushPendingInlineTargetClear(context);
			finishOffscreenPassBatch(context);
		}
		configureInlineTarget(width, height, clearColor, clearAlpha, clear, target);
		inlineTargetInterop = interop;
		context.beginOffscreenPass(offscreenViewport, clearColor, clearAlpha, false, target, interop);
		leaveOuterDraw();
		setView(width, height);
		copyViewport(activeViewport, offscreenViewport);
		batchProcessor.reset();
		inlineTargetActive = true;
	}

	public function switchTargetBundle(context:RenderContext, target:RenderTarget, width:Int, height:Int, clearColor:Int, clearAlpha:Float, clear:Bool, interop:Bool = false):Void
	{
		configureInlineTarget(width, height, clearColor, clearAlpha, clear, target);
		inlineTargetInterop = interop;
		context.switchOffscreenPass(offscreenViewport, clearColor, clearAlpha, false, target, interop);
		leaveOuterDraw();
		setView(width, height);
		copyViewport(activeViewport, offscreenViewport);
		batchProcessor.reset();
		inlineTargetActive = true;
	}

	/** Resume bookkeeping after a nested target popped its own GPU scope. */
	public function resumeTargetBundle(target:RenderTarget, width:Int, height:Int, interop:Bool):Void
	{
		configureInlineTarget(width, height, 0, 0, false, target);
		inlineTargetInterop = interop;
		inlineTargetActive = true;
	}

	public function drawInlineObject(root:DisplayObject, context:RenderContext, hostTransform:Matrix, alpha:Float, skipOwnTransform:Bool = false):Void
	{
		if (!inlineTargetActive) return;
		if (root == null) return;
		prepareInlineTargetForDraw(root, context, hostTransform, alpha);
		var caughtInlineError:Dynamic = null;
		var handledInline:Bool = false;
		try
		{
			if (!skipOwnTransform) handledInline = tryDrawInlineSimpleObject(root, context, hostTransform, alpha);
			if (!handledInline) drawObject(root, context, hostTransform, alpha, 0, skipOwnTransform);
		}
		catch (error:Dynamic)
		{
			caughtInlineError = error;
		}
		if (caughtInlineError != null) throw caughtInlineError;
	}

	public function endTargetBundle(context:RenderContext):Void
	{
		if (!inlineTargetActive) return;
		suspendTargetBundle(context);
		finalizeTargetBundle(context);
	}

	public function endInlineTargetBundle(context:RenderContext):Void
	{
		if (!inlineTargetActive) return;
		flushPendingInlineTargetClear(context);
		finishOffscreenPassBatch(context);
		resetInlineTargetState();
		returnToOuterDraw();
		context.popRenderTarget();
	}

	public function suspendTargetBundle(context:RenderContext):Void
	{
		if (!inlineTargetActive) return;
		flushPendingInlineTargetClear(context);
		finishOffscreenPassBatch(context);
		inlineTargetFinalizeInterop = inlineTargetInterop;
		resetInlineTargetState();
		returnToOuterDraw();
	}

	/**
		A target can be opened in the middle of a draw, as by a `RenderView` that draws what is in it when it is met. Where that draw
		is, which part of its target it can be seen in and which masks are open there is set aside until {@link returnToOuterDraw}.
	**/
	private function leaveOuterDraw():Void
	{
		if (outerDrawCount == outerDraws.length) outerDraws.push(new OuterDraw());
		var outer = outerDraws[outerDrawCount++];
		outer.viewDepth = viewDepth;
		outer.maskRuntime = maskRuntime;
		outer.viewRect.copyFrom(currentViewRect);
		copyViewport(outer.viewport, activeViewport);
		exchangeStacks(outer);
	}

	private function returnToOuterDraw():Void
	{
		if (outerDrawCount == 0) return;
		var outer = outerDraws[--outerDrawCount];
		exchangeStacks(outer);
		viewDepth = outer.viewDepth;
		view = views[viewDepth];
		maskRuntime = outer.maskRuntime;
		outer.maskRuntime = null;
		currentViewRect.copyFrom(outer.viewRect);
		copyViewport(activeViewport, outer.viewport);
	}

	/** The stacks aren't copied: what is drawn in the middle of a draw has some of its own, which are kept for the next time. */
	private function exchangeStacks(outer:OuterDraw):Void
	{
		var matrices = matrixStack, rects = rectStack, projections = projectionStack, points = pointStack, seen = views;
		var ways = maskWays, inMasks = masksOfMasks, inHand = masksInHand;
		matrixStack = outer.matrixStack;
		rectStack = outer.rectStack;
		projectionStack = outer.projectionStack;
		pointStack = outer.pointStack;
		views = outer.views;
		maskWays = outer.maskWays;
		masksOfMasks = outer.masksOfMasks;
		masksInHand = outer.masksInHand;
		outer.matrixStack = matrices;
		outer.rectStack = rects;
		outer.projectionStack = projections;
		outer.pointStack = points;
		outer.views = seen;
		outer.maskWays = ways;
		outer.masksOfMasks = inMasks;
		outer.masksInHand = inHand;
	}

	public function finalizeTargetBundle(context:RenderContext):Void
	{
		context.endOffscreenPass(inlineTargetFinalizeInterop);
		inlineTargetFinalizeInterop = false;
	}

	private inline function flushPendingInlineTargetClear(context:RenderContext):Void
	{
		if (!inlineTargetClearPending) return;
		context.clearCurrentRenderTarget(inlineTargetClearColor, inlineTargetClearAlpha, inlineTargetClearDepthStencil, inlineTargetClearPremultiplied);
		inlineTargetClearPending = false;
	}

	private inline function configureInlineTarget(width:Int, height:Int, clearColor:Int, clearAlpha:Float, clear:Bool, target:RenderTarget):Void
	{
		offscreenViewport.x = 0;
		offscreenViewport.y = 0;
		offscreenViewport.width = width;
		offscreenViewport.height = height;
		offscreenViewport.pixelRatio = 1.0;
		inlineTargetClearColor = clearColor;
		inlineTargetClearAlpha = clearAlpha;
		inlineTargetClearDepthStencil = target != null ? target.useDepthStencil : true;
		inlineTargetClearPremultiplied = target != null && target.texture != null && target.texture.data != null && target.texture.data.premultipliedAlpha;
		inlineTargetClearPending = clear;
		inlineTargetWidth = width;
		inlineTargetHeight = height;
	}

	private function drawStageChildren(stage:Stage, context:RenderContext, hostTransform:Matrix):Void
	{
		if (stage == null) return;
		stage.__drawings++;
		DisplayObject.__extentFrame++;
		drawChildren(stage.__getChildrenUnsafe(), context, hostTransform, 1.0, 0, null);
	}

	/** Draws children of an object drawn with `world`: those that are on the target, and aren't clipped off it. */
	private function drawChildren(children:Array<DisplayObject>, context:RenderContext, world:Matrix, worldAlpha:Float, depth:Int, projection:Projection3D):Void
	{
		var childIndex = 0;
		var childCount = children.length;
		var view = this.view;
		var determinant = world.a * world.d - world.b * world.c;
		// One child is where its parent is, which has been looked at
		if (childCount < 2 || view.allIn || !skipsUnseen || projection != null || determinant == 0.0)
		{
			while (childIndex < childCount)
			{
				drawObject(children[childIndex], context, world, worldAlpha, depth, false, false, projection);
				childIndex++;
			}
			return;
		}

		// The view, as the children are placed
		var a = world.d / determinant, b = -world.b / determinant, c = -world.c / determinant, d = world.a / determinant;
		var viewLeft = view.left - VIEW_MARGIN - world.tx, viewRight = view.right + VIEW_MARGIN - world.tx;
		var viewTop = view.top - VIEW_MARGIN - world.ty, viewBottom = view.bottom + VIEW_MARGIN - world.ty;
		var aLeft = a * viewLeft, aRight = a * viewRight, cTop = c * viewTop, cBottom = c * viewBottom;
		var bLeft = b * viewLeft, bRight = b * viewRight, dTop = d * viewTop, dBottom = d * viewBottom;
		var left = (aLeft < aRight ? aLeft : aRight) + (cTop < cBottom ? cTop : cBottom);
		var right = (aLeft < aRight ? aRight : aLeft) + (cTop < cBottom ? cBottom : cTop);
		var top = (bLeft < bRight ? bLeft : bRight) + (dTop < dBottom ? dTop : dBottom);
		var bottom = (bLeft < bRight ? bRight : bLeft) + (dTop < dBottom ? dBottom : dTop);
		// The view turned is a box that holds more than the view, so what is in the box may not be
		var upright = (world.b == 0.0 && world.c == 0.0) || (world.a == 0.0 && world.d == 0.0);

		while (childIndex < childCount)
		{
			var child = children[childIndex++];
			if (!child.visible || child.alpha <= 0.0) continue;
			if (child._extentState != DisplayObject.EXTENT_UNKNOWN || child.__knowExtent())
			{
				switch (child._extentState)
				{
					case DisplayObject.EXTENT_NOWHERE:
						continue;
					case DisplayObject.EXTENT_KNOWN:
						if (child._extentLeft > right || child._extentRight < left || child._extentTop > bottom || child._extentBottom < top)
						{
							stats.skippedObjects++;
							continue;
						}
						if (upright && child._extentLeft >= left && child._extentRight <= right && child._extentTop >= top && child._extentBottom <= bottom)
						{
							view.allIn = true;
							drawObject(child, context, world, worldAlpha, depth, false, false, projection);
							view.allIn = false;
							continue;
						}
					default:
				}
			}
			drawObject(child, context, world, worldAlpha, depth, false, false, projection);
		}
	}

	/** How far past the edges of what can be seen something still counts as seen, in pixels: what is drawn may be moved on to whole ones. */
	private static inline final VIEW_MARGIN:Float = 2.0;

	/** The target being drawn into is this large, and nothing clips what is drawn into it. */
	private function setView(width:Float, height:Float):Void
	{
		currentViewRect.setTo(0.0, 0.0, width, height);
		viewDepth = 0;
		view = views[0];
		view.setTo(0.0, 0.0, width, height);
		// What was open when a draw before this one failed
		maskWays.resize(0);
		masksOfMasks.resize(0);
		masksInHand.resize(0);
		maskRuntime = null;
	}

	/**
		What is drawn from here on goes into a target of its own, until {@link leaveTarget}: that is what it is cut to, and where a
		filter, a blend or a view in it finds what is on the target, not the screen.

		@return What to give `leaveTarget`.
	**/
	private function enterTarget(viewport:Viewport):Int
	{
		var outerDepth = viewDepth;
		nextView().setTo(0.0, 0.0, viewport.width, viewport.height);
		copyViewport(view.outerViewport, activeViewport);
		view.outerRect.copyFrom(currentViewRect);
		copyViewport(activeViewport, viewport);
		currentViewRect.setTo(0.0, 0.0, viewport.width, viewport.height);
		return outerDepth;
	}

	private function leaveTarget(outerDepth:Int):Void
	{
		var left = views[outerDepth + 1];
		copyViewport(activeViewport, left.outerViewport);
		currentViewRect.copyFrom(left.outerRect);
		popView(outerDepth);
	}

	/** Nothing is drawn outside `clip`, in pixels of the target, until {@link popView}. @return What to give it. */
	private function pushClippedView(clip:Rectangle):Int
	{
		var outer = view, outerDepth = viewDepth;
		var left = ClipPixels.left(clip), top = ClipPixels.top(clip), right = ClipPixels.right(clip), bottom = ClipPixels.bottom(clip);
		nextView().setTo(left > outer.left ? left : outer.left, top > outer.top ? top : outer.top, right < outer.right ? right : outer.right,
			bottom < outer.bottom ? bottom : outer.bottom);
		return outerDepth;
	}

	/** Whether nothing that can be seen is inside `clip`, in pixels of the target. */
	private function cutsAll(clip:Rectangle):Bool
	{
		if (!skipsUnseen) return false;
		var left = ClipPixels.left(clip), top = ClipPixels.top(clip), right = ClipPixels.right(clip), bottom = ClipPixels.bottom(clip);
		return right <= left || bottom <= top || right <= view.left || left >= view.right || bottom <= view.top || top >= view.bottom;
	}

	/**
		Whether everything `object` draws where it can be seen is inside `clip`, in pixels of the target. Then it is drawn along
		with what is around it: a clip ends the batch where it starts, and again where it stops.
	**/
	private function cutsNothing(clip:Rectangle, object:DisplayObject, parentTransform:Matrix, skipOwnTransform:Bool, projection:Projection3D):Bool
	{
		if (!skipsUnseen) return false;
		var left = ClipPixels.left(clip), top = ClipPixels.top(clip), right = ClipPixels.right(clip), bottom = ClipPixels.bottom(clip);
		if (left <= Math.ffloor(view.left) && top <= Math.ffloor(view.top) && right >= Math.fceil(view.right) && bottom >= Math.fceil(view.bottom)) return true;

		if (projection != null || skipOwnTransform || !object.__knowExtent()) return false;
		if (object._extentState != DisplayObject.EXTENT_KNOWN) return false;
		var x1 = object._extentLeft, y1 = object._extentTop, x2 = object._extentRight, y2 = object._extentBottom;
		if (parentTransform == null) return x1 >= left && x2 <= right && y1 >= top && y2 <= bottom;
		var a = parentTransform.a, b = parentTransform.b, c = parentTransform.c, d = parentTransform.d, tx = parentTransform.tx, ty = parentTransform.ty;
		return (a < 0.0 ? a * x2 : a * x1) + (c < 0.0 ? c * y2 : c * y1) + tx >= left && (a < 0.0 ? a * x1 : a * x2) + (c < 0.0 ? c * y1 : c * y2) + tx <= right
			&& (b < 0.0 ? b * x2 : b * x1) + (d < 0.0 ? d * y2 : d * y1) + ty >= top && (b < 0.0 ? b * x1 : b * x2) + (d < 0.0 ? d * y1 : d * y2) + ty <= bottom;
	}

	private inline function nextView():DrawView
	{
		if (++viewDepth == views.length) views.push(new DrawView());
		return view = views[viewDepth];
	}

	private inline function popView(outerDepth:Int):Void
	{
		viewDepth = outerDepth;
		view = views[outerDepth];
	}

	private inline function resetInlineTargetState():Void
	{
		inlineTargetActive = false;
		inlineTargetClearPending = false;
		inlineTargetInterop = false;
		inlineTargetWidth = 0;
		inlineTargetHeight = 0;
	}

	private inline function prepareInlineTargetForDraw(object:DisplayObject, context:RenderContext, parentTransform:Matrix, parentAlpha:Float):Void
	{
		if (!inlineTargetClearPending) return;
		if (object == null || !object.visible || object.alpha <= 0.0) return;
		if (canSkipInlineTargetClear(object, parentTransform, parentAlpha))
		{
			inlineTargetClearPending = false;
			return;
		}

		flushPendingInlineTargetClear(context);
	}

	#if telemetry
	private function tryDrawInlineSimpleObject(object:DisplayObject, context:RenderContext, parentTransform:Matrix, parentAlpha:Float):Bool
	{
		if (!telemetryDetailCaptureEnabled) return tryDrawInlineSimpleObjectUnrecorded(object, context, parentTransform, parentAlpha);
		telemetryCapture.pushObject(object, 0);
		var drawn = try tryDrawInlineSimpleObjectUnrecorded(object, context, parentTransform, parentAlpha) catch (error:Dynamic)
		{
			telemetryCapture.popObject();
			throw error;
		}
		telemetryCapture.popObject();
		return drawn;
	}

	private function tryDrawInlineSimpleObjectUnrecorded(object:DisplayObject, context:RenderContext, parentTransform:Matrix, parentAlpha:Float):Bool
	#else
	private function tryDrawInlineSimpleObject(object:DisplayObject, context:RenderContext, parentTransform:Matrix, parentAlpha:Float):Bool
	#end
	{
		if (!object.visible || object.alpha <= 0.0) return true;
		if (object._clipRect != null || object.mask != null || object.filter != null) return false;
		if (object._renderKind != DisplayObject.KIND_MESH) return false;

		var mesh:Mesh = cast object;
		var world = getMatrixAtDepth(0);
		object.__copyConcatenatedMatrix(parentTransform, world);
		var worldAlpha = parentAlpha * object.alpha;
		var meshBatch:MeshBatch = mesh._meshKind == Mesh.KIND_BATCH ? cast mesh : null;
		if (meshBatch != null) prepareMeshBatch(meshBatch);
		if (canUseStandaloneMeshBatchFastPath(meshBatch))
		{
			if (textureUsageObserver != null) textureUsageObserver.observeTexture(meshBatch.material.texture);
			finishStandaloneMeshBarrier(context);
			var drawn = context.getDrawCallCount();
			context.drawStandaloneMeshBatch(meshBatch, world, worldAlpha);
			batchProcessor.ends.add(BatchEndReason.STANDALONE_MESH_BATCH, context.getDrawCallCount() - drawn);
			#if telemetry
			recordDirectDrawGroup("standalone_mesh_batch", meshBatch.__getRenderBlendMode(), meshBatch.getQuadCountEstimate(), meshBatch.numVertices, meshBatch.numIndices,
				false, meshBatch.material, meshBatch.material != null ? meshBatch.material.texture : null, null, "standalone mesh batch");
			#end
			return true;
		}
		else if (meshBatch != null && meshBatch.__usesPacketMeshes())
		{
			meshBatch.__enqueuePackets(batchProcessor, world, worldAlpha, null, context);
		}
		else
		{
			batchProcessor.addMesh(mesh, world, worldAlpha, context);
		}

		return true;
	}

	/** Before it is chosen how the batch is drawn: with its textures where they are now, it can have another number of packets. */
	private inline function prepareMeshBatch(meshBatch:MeshBatch, ?projection:Projection3D):Void
	{
		meshBatch.__syncTexturePlacement();
		// Neither is drawn as instances
		if (!meshBatch.batchable || projection != null) meshBatch.__prepareStandaloneDraw();
	}

	private inline function canUseStandaloneMeshBatchFastPath(meshBatch:MeshBatch, ?projection:Projection3D):Bool
	{
		return projection == null
			&& meshBatch != null
			&& !meshBatch.batchable
			&& !meshBatch.__usesPacketMeshes()
			&& meshBatch.material != null
			&& meshBatch.material.supportsSingleFastPath()
			&& (meshBatch.material.texture == null || meshBatch.material.texture.data.placement == null);
	}

	private function canSkipInlineTargetClear(object:DisplayObject, parentTransform:Matrix, parentAlpha:Float):Bool
	{
		if (object == null) return false;
		if (object._clipRect != null || object.mask != null || object.filter != null) return false;
		if (object._renderKind != DisplayObject.KIND_MESH) return false;
		if (inlineTargetWidth <= 0 || inlineTargetHeight <= 0) return false;

		var mesh:Mesh = cast object;
		var material = mesh.material;
		if (material == null || material.texture != null || !material.supportsSingleFastPath()) return false;
		if (mesh.__getRenderBlendMode() != BlendMode.NORMAL) return false;

		var worldAlpha = parentAlpha * object.alpha;
		if (Math.abs(worldAlpha - 1.0) > 0.0001) return false;

		var raw = mesh.vertexData != null ? mesh.vertexData.rawData : null;
		if (raw == null) return false;
		for (vertexID in 0...mesh.numVertices)
		{
			var alphaOffset = vertexID * VertexData.ELEMENTS_PER_VERTEX + 7;
			if (Math.abs(raw[alphaOffset] - 1.0) > 0.0001) return false;
		}

		var world = getMatrixAtDepth(0);
		object.__copyConcatenatedMatrix(parentTransform, world);
		if (Math.abs(world.b) > 0.0001 || Math.abs(world.c) > 0.0001) return false;

		var bounds = mesh.getLocalBounds(tempBounds);
		if (bounds.width <= 0.0 || bounds.height <= 0.0) return false;

		var left = world.a * bounds.x + world.tx;
		var right = world.a * (bounds.x + bounds.width) + world.tx;
		var top = world.d * bounds.y + world.ty;
		var bottom = world.d * (bounds.y + bounds.height) + world.ty;
		var minX = left < right ? left : right;
		var maxX = left > right ? left : right;
		var minY = top < bottom ? top : bottom;
		var maxY = top > bottom ? top : bottom;

		return Math.abs(minX) <= 0.0001
			&& Math.abs(minY) <= 0.0001
			&& Math.abs(maxX - inlineTargetWidth) <= 0.0001
			&& Math.abs(maxY - inlineTargetHeight) <= 0.0001;
	}

	#if telemetry
	private function drawObject(object:DisplayObject, context:RenderContext, parentTransform:Matrix, parentAlpha:Float, depth:Int, skipOwnTransform:Bool = false,
			ignoreCurrentFilter:Bool = false, ?projection:Projection3D):Void
	{
		if (!telemetryDetailCaptureEnabled)
		{
			drawObjectUnrecorded(object, context, parentTransform, parentAlpha, depth, skipOwnTransform, ignoreCurrentFilter, projection);
			return;
		}
		telemetryCapture.pushObject(object, depth);
		try
		{
			drawObjectUnrecorded(object, context, parentTransform, parentAlpha, depth, skipOwnTransform, ignoreCurrentFilter, projection);
		}
		catch (error:Dynamic)
		{
			telemetryCapture.popObject();
			throw error;
		}
		telemetryCapture.popObject();
	}

	private function drawObjectUnrecorded(object:DisplayObject, context:RenderContext, parentTransform:Matrix, parentAlpha:Float, depth:Int,
			skipOwnTransform:Bool, ignoreCurrentFilter:Bool, projection:Projection3D):Void
	#else
	private function drawObject(object:DisplayObject, context:RenderContext, parentTransform:Matrix, parentAlpha:Float, depth:Int, skipOwnTransform:Bool = false,
			ignoreCurrentFilter:Bool = false, ?projection:Projection3D):Void
	#end
	{
		if (!object.visible || object.alpha <= 0.0) return;
		stats.drawnObjects++;
		// Display objects that are currently assigned as masks render through drawMaskTree
		// and should not also appear in the normal scene traversal.
		if (object.__isAssignedMask()) return;
		if (deferNativeResolution && object._nativeResolution && nestedTargetDepth == 0 && projection == null)
		{
			deferNative(object, parentTransform, parentAlpha);
			return;
		}
		var flattened = object._flattenTexture != null;

		var world = getMatrixAtDepth(depth);
		var renderKind = object._renderKind;
		var projectedSprite:Sprite = renderKind == DisplayObject.KIND_PROJECTED_SPRITE ? cast object : null;
		var activeProjection = projection;
		if (projectedSprite != null && !projectedSprite.isFlat)
		{
			world.identity();
			if (activeProjection == null) activeProjection = getProjectionAtDepth(depth).configureRoot(projectedSprite, parentTransform);
			else activeProjection = getProjectionAtDepth(depth).configureNested(projectedSprite, activeProjection, parentTransform);
			if (activeProjection.shouldCull(projectedSprite.cullMode)) return;
		}
		else if (skipOwnTransform)
		{
			if (parentTransform != null) world.copyFrom(parentTransform);
			else world.identity();
		}
		else
		{
			object.__copyConcatenatedMatrix(parentTransform, world);
		}
		if (object.__observesRenderTransform) object.__onRenderTransform(activeProjection == null ? world : null);

		var worldAlpha = parentAlpha * object.alpha;
		if (projection == null && renderKind == DisplayObject.KIND_CONTAINER)
		{
			var directContainer:DisplayObjectContainer = cast object;
			if (directContainer.__canUseDirectChildTraversal(ignoreCurrentFilter)
				&& (object == ignoredCompositeRoot || !BlendMode.requiresBackdrop(object.blendMode)))
			{
				drawContainerChildren(directContainer, context, world, worldAlpha, depth, null);
				return;
			}
		}

		var clipRect = !flattened ? object._clipRect : null;
		var outerView = viewDepth;
		var outerNativeCut = nativeCut;
		var notesCuts = deferNativeResolution && nestedTargetDepth == 0 && activeProjection == null;
		if (clipRect != null)
		{
			var clip = activeProjection != null ? activeProjection.transformRectangle(world, clipRect, getRectAtDepth(depth)) : transformRectangle(world, clipRect, getRectAtDepth(depth));
			if (cutsAll(clip))
			{
				stats.drawnObjects--;
				stats.skippedObjects++;
				return;
			}
			if (notesCuts) noteNativeCut(object, null, world, parentTransform, skipOwnTransform);
			if (cutsNothing(clip, object, parentTransform, skipOwnTransform, activeProjection)) clipRect = null;
			else
			{
				finishClipRectBarrier(context);
				context.pushClipRect(clip);
				pushClippedView(clip);
			}
		}

		var mask = !flattened ? object.mask : null;
		if (mask != null)
		{
			var outerRuntime = maskRuntime;
			maskRuntime = runtime != null ? runtime : object.runtime;
			openMask(mask, context, world, depth + 1, activeProjection, object, parentTransform, skipOwnTransform);
			maskRuntime = outerRuntime;
			if (notesCuts) noteNativeCut(object, mask, world, parentTransform, skipOwnTransform);
		}

		renderObjectContents(object, context, world, worldAlpha, depth, ignoreCurrentFilter, activeProjection);
		nativeCut = outerNativeCut;

		if (mask != null)
		{
			var outerRuntime = maskRuntime;
			maskRuntime = runtime != null ? runtime : object.runtime;
			closeMask(mask, context, world, depth + 1, activeProjection);
			maskRuntime = outerRuntime;
		}

		if (clipRect != null)
		{
			finishClipRectBarrier(context);
			context.popClipRect();
			popView(outerView);
		}
	}

	/** Nested in its own target: native-resolution subtrees inside draw with it, not over the scene. */
	private function drawFilteredObject(object:DisplayObject, filter:FragmentFilter, context:RenderContext, worldTransform:Matrix, worldAlpha:Float, depth:Int):Void
	{
		nestedTargetDepth++;
		drawFilteredObjectNested(object, filter, context, worldTransform, worldAlpha, depth);
		nestedTargetDepth--;
	}

	private function drawFilteredObjectNested(object:DisplayObject, filter:FragmentFilter, context:RenderContext, worldTransform:Matrix, worldAlpha:Float, depth:Int):Void
	{
		var filterScale = object.runtime != null && object.runtime.config != null ? object.runtime.config.contentScaleFactor : 1.0;
		var paddingLeft = filter.getPaddingLeftForScale(filterScale);
		var paddingRight = filter.getPaddingRightForScale(filterScale);
		var paddingTop = filter.getPaddingTopForScale(filterScale);
		var paddingBottom = filter.getPaddingBottomForScale(filterScale);

		// Only the part on the target (and what bleeds onto it from just off it) is captured: a filter on a whole scene
		// (a stage zoomed in, a world far wider than the screen) would otherwise ask for a target past what the GPU makes
		var worldScale = Math.max(Math.sqrt(worldTransform.a * worldTransform.a + worldTransform.b * worldTransform.b),
			Math.sqrt(worldTransform.c * worldTransform.c + worldTransform.d * worldTransform.d));
		var bleed = Math.max(Math.max(paddingLeft, paddingRight), Math.max(paddingTop, paddingBottom)) * worldScale;
		var target = getLocalTarget(worldTransform, FILTER_CLIP_MARGIN + bleed, depth, filterTargetScratch);

		// So the content needn't be measured past that part, nor past the clip rectangle
		var objectClipRect = object._clipRect;
		var cover = target;
		if (objectClipRect != null) cover = target != null ? target.intersection(objectClipRect, filterCoverScratch) : objectClipRect;
		// With less padding than none, what is past it could still show
		if (paddingLeft < 0.0 || paddingRight < 0.0 || paddingTop < 0.0 || paddingBottom < 0.0) cover = null;

		var bounds = getFilteredContentBounds(object, tempBounds, cover);
		if (objectClipRect != null)
		{
			bounds = bounds.intersection(objectClipRect, tempBounds);
		}

		if (paddingLeft != 0.0 || paddingRight != 0.0 || paddingTop != 0.0 || paddingBottom != 0.0)
		{
			bounds.x -= paddingLeft;
			bounds.y -= paddingTop;
			bounds.width += paddingLeft + paddingRight;
			bounds.height += paddingTop + paddingBottom;
		}

		if (target != null) clipToRectangle(bounds, target);
		if (bounds.width <= 0.0 || bounds.height <= 0.0) return;
		if (object.runtime == null) return;

		// What's left can still be past the GPU's largest texture when the object is drawn far smaller than its own size:
		// captured at a lower scale then, as it is shown smaller anyway
		var maxSize = context.getMaxTextureSize();
		if (maxSize > 0)
		{
			var fit = Math.min((maxSize - 2) / (bounds.width * filterScale), (maxSize - 2) / (bounds.height * filterScale));
			if (fit < 1.0) filterScale *= fit;
		}

		// Keep filter capture textures stable while animated children nudge local bounds
		// by tiny subpixel amounts from frame to frame.
		extendRectangleToWholePixels(bounds, filterScale);

		var renderWidth = snappedPixelLength(bounds.width, filterScale);
		var renderHeight = snappedPixelLength(bounds.height, filterScale);
		if (renderWidth <= 0 || renderHeight <= 0) return;
		// tempBounds is shared: a filtered descendant drawn into the capture below reuses it
		var boundsX = bounds.x, boundsY = bounds.y, boundsWidth = bounds.width, boundsHeight = bounds.height;

		var filterTexture = filter.getCacheTexture(object.runtime, renderWidth, renderHeight);
		// Drawn upside down so the capture holds the content top row first: filter shaders get a top-left origin
		filterTexture.data.topRowFirst = true;
		var translation = getMatrixAtDepth(depth);
		translation.setTo(filterScale, 0.0, 0.0, -filterScale, -boundsX * filterScale, renderHeight + boundsY * filterScale);

		offscreenViewport.x = 0;
		offscreenViewport.y = 0;
		offscreenViewport.width = renderWidth;
		offscreenViewport.height = renderHeight;
		offscreenViewport.pixelRatio = 1.0;

		context.pushRenderTarget(filterTexture.renderTarget, offscreenViewport, 0x000000, 0.0, true);
		var outerView = enterTarget(offscreenViewport);
		drawObject(object, context, translation, 1.0, depth, true, true);
		leaveTarget(outerView);
		finishFilterCaptureBarrier(context);
		context.popRenderTarget();

		var directFilter = filter.getDirectPass(object.runtime, renderWidth, renderHeight);
		var filteredTransform = getMatrixAtDepth(depth + 1);
		filteredTransform.copyFrom(worldTransform);
		appendTranslation(filteredTransform, boundsX, boundsY);
		var filteredAlpha = object.alpha > 0.0 ? worldAlpha / object.alpha : worldAlpha;
		if (directFilter != null)
		{
			context.drawFilteredQuad(filteredTransform, boundsWidth, boundsHeight, filteredAlpha, object.__getRenderBlendMode(), filterTexture, directFilter);
			#if telemetry
			recordDirectDrawGroup("filtered_quad", object.__getRenderBlendMode(), 1, 4, 6, false, null, filterTexture, null,
				describeClassInstance(directFilter, "direct filter"));
			#end
			filter.releaseCacheTexture();
		}
		else
		{
			var resultTexture = filter.process(context, object.runtime, filterTexture, renderWidth, renderHeight);
			context.drawTexturedQuad(filteredTransform, boundsWidth, boundsHeight, filteredAlpha, object.__getRenderBlendMode(), resultTexture);
			#if telemetry
			recordDirectDrawGroup("filtered_quad", object.__getRenderBlendMode(), 1, 4, 6, false, null, resultTexture, null,
				describeClassInstance(filter, "processed filter"));
			#end
			filter.releaseCacheTexture();
		}
	}

	/** How far past the target's edges a filtered object's capture reaches, besides its filter's own padding. **/
	private static inline final FILTER_CLIP_MARGIN:Float = 2.0;

	/** How far past the target's edges a clipped source cache must reach, so filters on content just off it still bleed in. **/
	private static inline final SOURCE_CACHE_CLIP_MARGIN:Float = 64.0;

	/**
		The extra share of the target's size a clipped source cache takes in on each side when it is drawn again because
		the container moved past it, so it can move that far again before the cache has to follow.
	**/
	private static inline final SOURCE_CACHE_CLIP_SLACK:Float = 0.25;

	private var sourceCacheClipBounds:Rectangle = new Rectangle();

	/** Nested in its own target: native-resolution subtrees inside draw with it, not over the scene. */
	private function prepareSourceCachedContainer(container:DisplayObjectContainer, context:RenderContext, depth:Int, ?projection:Projection3D,
			?worldTransform:Matrix):Bool
	{
		nestedTargetDepth++;
		var prepared = prepareSourceCachedContainerNested(container, context, depth, projection, worldTransform);
		nestedTargetDepth--;
		return prepared;
	}

	private function prepareSourceCachedContainerNested(container:DisplayObjectContainer, context:RenderContext, depth:Int, ?projection:Projection3D,
			?worldTransform:Matrix):Bool
	{
		if (projection != null || container == null || !container.__supportsSourceCache()) return false;
		if (container.runtime == null) return false;

		// Not tempBounds: the children drawn into the cache reuse it (a filtered one does), and these are stored as the cache's
		var bounds = getFilteredContentBounds(container, getRectAtDepth(depth));
		if (bounds.width <= 0.0 || bounds.height <= 0.0)
		{
			container.__clearSourceCache();
			return true;
		}

		if (worldTransform != null && container.cacheClipsToTarget)
		{
			var full = sourceCacheClipBounds.copyFrom(bounds);
			clipToTarget(bounds, worldTransform, SOURCE_CACHE_CLIP_MARGIN, depth);
			if (bounds.width <= 0.0 || bounds.height <= 0.0)
			{
				container.__clearSourceCache();
				return true;
			}
			// Keep the cache while it still covers the part on the target. When the container moved past it, draw it again
			// with some slack to move into; when its content changed, it's drawn again anyway, so only the margin
			var cached = container._sourceCacheBounds;
			var dirty = container.__isSourceCacheDirty() || container._sourceCacheTexture == null;
			if (!dirty && cached.containsRect(bounds)) bounds.copyFrom(cached);
			else if (!dirty)
			{
				bounds.copyFrom(full);
				clipToTarget(bounds, worldTransform, SOURCE_CACHE_CLIP_MARGIN, depth, SOURCE_CACHE_CLIP_SLACK);
			}
		}

		var runtimeScale = container.runtime != null && container.runtime.config != null ? container.runtime.config.contentScaleFactor : 1.0;
		extendRectangleToWholePixels(bounds, runtimeScale);
		if (bounds.width <= 0.0 || bounds.height <= 0.0)
		{
			container.__clearSourceCache();
			return true;
		}

		var rebuildCache = container.__isSourceCacheDirty() || !container.__matchesSourceCacheBounds(bounds, runtimeScale);
		if (rebuildCache && !container.__isSourceCacheCompatible())
		{
			container.__clearSourceCache();
			return false;
		}

		finishSourceCacheBarrier(context);

		var sourceTexture = container._sourceCacheTexture;
		if (rebuildCache)
		{
			if (sourceTexture != null && (!container.__matchesSourceCacheBounds(bounds, runtimeScale) || sourceTexture.runtime != container.runtime))
			{
				container.__clearSourceCache();
				sourceTexture = null;
			}

			if (sourceTexture == null)
			{
				sourceTexture = container.runtime.createRenderTexture(bounds.width, bounds.height, true, true, runtimeScale);
				container._sourceCacheTexture = sourceTexture;
			}

			var sourceWidth = snappedPixelLength(bounds.width, runtimeScale);
			var sourceHeight = snappedPixelLength(bounds.height, runtimeScale);
			var sourceTranslation = getMatrixAtDepth(depth);
			sourceTranslation.setTo(runtimeScale, 0.0, 0.0, runtimeScale, -bounds.x * runtimeScale, -bounds.y * runtimeScale);

			offscreenViewport.x = 0;
			offscreenViewport.y = 0;
			offscreenViewport.width = sourceWidth;
			offscreenViewport.height = sourceHeight;
			offscreenViewport.pixelRatio = 1.0;

			context.pushRenderTarget(sourceTexture.renderTarget, offscreenViewport, 0x000000, 0.0, true);
			var outerView = enterTarget(offscreenViewport);
			drawChildren(container.__getChildrenUnsafe(), context, sourceTranslation, 1.0, depth + 1, null);
			leaveTarget(outerView);
			finishSourceCacheBarrier(context);
			context.popRenderTarget();
			container.__markSourceCacheClean(bounds);
		}

		return true;
	}

	/**
		Narrows local `bounds` to the active render target, grown by `margin` and by `slack` times its size on each side,
		mapped back through `worldTransform`; empty when they don't overlap.
	**/
	private function clipToTarget(bounds:Rectangle, worldTransform:Matrix, margin:Float, depth:Int, slack:Float = 0.0):Void
	{
		var target = getLocalTarget(worldTransform, margin, depth, filterTargetScratch, slack);
		if (target != null) clipToRectangle(bounds, target);
	}

	/**
		The active render target, grown by `margin` and by `slack` times its size on each side, mapped back through
		`worldTransform` into `out`; `null` when there isn't one.
	**/
	private function getLocalTarget(worldTransform:Matrix, margin:Float, depth:Int, out:Rectangle, slack:Float = 0.0):Rectangle
	{
		var width = activeViewport.width, height = activeViewport.height;
		if (width <= 0 || height <= 0) return null;
		var inverse = getMatrixAtDepth(depth + 1).copyFrom(worldTransform);
		inverse.invert();
		var left = -margin - width * slack, top = -margin - height * slack;
		var right = width + margin + width * slack, bottom = height + margin + height * slack;
		var minX = Math.POSITIVE_INFINITY, minY = Math.POSITIVE_INFINITY, maxX = Math.NEGATIVE_INFINITY, maxY = Math.NEGATIVE_INFINITY;
		for (corner in 0...4)
		{
			var x = (corner & 1) == 0 ? left : right, y = (corner & 2) == 0 ? top : bottom;
			var localX = inverse.a * x + inverse.c * y + inverse.tx, localY = inverse.b * x + inverse.d * y + inverse.ty;
			if (localX < minX) minX = localX;
			if (localX > maxX) maxX = localX;
			if (localY < minY) minY = localY;
			if (localY > maxY) maxY = localY;
		}
		return out.setTo(minX, minY, maxX - minX, maxY - minY);
	}

	/** Narrows `bounds` to `rect`; empty when they don't overlap. **/
	private function clipToRectangle(bounds:Rectangle, rect:Rectangle):Void
	{
		var clipLeft = Math.max(bounds.x, rect.x), clipTop = Math.max(bounds.y, rect.y);
		var clipRight = Math.min(bounds.right, rect.right), clipBottom = Math.min(bounds.bottom, rect.bottom);
		if (clipRight <= clipLeft || clipBottom <= clipTop) bounds.setTo(bounds.x, bounds.y, 0, 0);
		else bounds.setTo(clipLeft, clipTop, clipRight - clipLeft, clipBottom - clipTop);
	}

	private function drawSourceCachedContainer(container:DisplayObjectContainer, context:RenderContext, worldTransform:Matrix, worldAlpha:Float, depth:Int,
			?projection:Projection3D, forMask:Bool = false):Bool
	{
		if (!prepareSourceCachedContainer(container, context, depth + 1, projection, worldTransform)) return false;

		var sourceTexture = container._sourceCacheTexture;
		if (sourceTexture == null) return true;

		var bounds = container._sourceCacheBounds;
		var finalTransform = getMatrixAtDepth(depth + 2);
		finalTransform.copyFrom(worldTransform);
		appendTranslation(finalTransform, bounds.x, bounds.y);
		var renderBlendMode = forMask ? BlendMode.NORMAL : container.__getRenderBlendMode();
		batchProcessor.addTexturedQuad(sourceTexture, finalTransform, bounds.width, bounds.height, worldAlpha, renderBlendMode, context);
		return true;
	}

	/**
	 * `DisplayObject.backdropFilter`: copies what is drawn under `object`'s bounds (on the target, never more), scales it
	 * down for a filter that runs at less than full resolution, runs the filter and draws the result over the bounds,
	 * each fragment reading it where it lies on the target. The copy and the passes use the filter's pooled textures.
	 */
	private function drawBackdrop(object:DisplayObject, filter:FragmentFilter, context:RenderContext, worldTransform:Matrix, worldAlpha:Float, depth:Int):Void
	{
		if (object.runtime == null) return;
		var bounds = object.getLocalBounds(getRectAtDepth(depth));
		var objectClipRect = object._clipRect;
		if (objectClipRect != null) bounds = bounds.intersection(objectClipRect, getRectAtDepth(depth));
		if (bounds.width <= 0.0 || bounds.height <= 0.0) return;

		var screenBounds = transformRectangle(worldTransform, bounds, getRectAtDepth(depth + 1));
		extendRectangleToWholePixels(screenBounds, 1.0);
		var region = screenBounds.intersection(currentViewRect, getRectAtDepth(depth + 2));
		if (region.width <= 0.0 || region.height <= 0.0) return;
		extendRectangleToWholePixels(region, 1.0);
		var width = snappedPixelLength(region.width, 1.0), height = snappedPixelLength(region.height, 1.0);
		if (width <= 0 || height <= 0) return;

		var glass:BackdropBlurFilter = Std.downcast(filter, BackdropBlurFilter);
		var resolution = glass != null ? glass.resolution : 1.0;
		if (backdropPresenter == null)
		{
			backdropPresenter = new BackdropPresentFilter();
			backdropDownsample = new FragmentFilter();
		}
		var copied = getRectAtDepth(depth + 3);
		var caughtError:Dynamic = null;
		try
		{
			var copy = filter.getCacheTexture(object.runtime, width, height);
			// A copy of the target, in its own row order; the presenter reads it by fragment position
			copy.data.topRowFirst = false;
			context.copyCurrentRenderTargetToTexture(copy, region, copied);
			var source:Texture = copy;
			var passWidth = width, passHeight = height;
			if (resolution < 1.0)
			{
				passWidth = Std.int(Math.max(1, Math.round(width * resolution)));
				passHeight = Std.int(Math.max(1, Math.round(height * resolution)));
				var small = filter.getCacheTexture(object.runtime, passWidth, passHeight);
				filter.runPass(context, small, copy, passWidth, passHeight, backdropDownsample);
				source = small;
			}
			var result = filter.process(context, object.runtime, source, passWidth, passHeight);
			if (glass != null) backdropPresenter.configure(result, copied, result, bounds.width, bounds.height, glass.tint, glass.tintAlpha, glass.saturation,
				glass.cornerRadius);
			else backdropPresenter.configure(result, copied, result, bounds.width, bounds.height, 0xFFFFFF, 0.0, 1.0, 0.0);
			var transform = getMatrixAtDepth(depth + 4);
			transform.copyFrom(worldTransform);
			appendTranslation(transform, bounds.x, bounds.y);
			context.drawFilteredQuad(transform, bounds.width, bounds.height, worldAlpha, BlendMode.NORMAL, result, backdropPresenter);
			#if telemetry
			recordDirectDrawGroup("backdrop_quad", BlendMode.NORMAL, 1, 4, 6, false, null, result, null, describeClassInstance(filter, "backdrop filter"));
			#end
		}
		catch (error:Dynamic)
		{
			caughtError = error;
		}
		backdropPresenter.clear();
		filter.releaseCacheTexture();
		if (caughtError != null) throw caughtError;
	}

	#if !disable_advanced_compositing
	/** Nested in its own target: native-resolution subtrees inside draw with it, not over the scene. */
	private function drawCompositeObject(object:DisplayObject, mode:BlendMode, filter:FragmentFilter, context:RenderContext, worldTransform:Matrix, worldAlpha:Float,
			depth:Int):Void
	{
		nestedTargetDepth++;
		drawCompositeObjectNested(object, mode, filter, context, worldTransform, worldAlpha, depth);
		nestedTargetDepth--;
	}

	private function drawCompositeObjectNested(object:DisplayObject, mode:BlendMode, filter:FragmentFilter, context:RenderContext, worldTransform:Matrix,
			worldAlpha:Float, depth:Int):Void
	{
		var flattened = object._flattenTexture != null;
		var cachedContainer:DisplayObjectContainer = !flattened && object._clipRect == null ? Std.downcast(object, DisplayObjectContainer) : null;
		var useSourceCache = cachedContainer != null && prepareSourceCachedContainer(cachedContainer, context, depth + 21, null, worldTransform);
		var cachedSourceBounds = useSourceCache ? getRectAtDepth(depth + 23).copyFrom(cachedContainer._sourceCacheBounds) : null;
		var bounds = flattened ? tempBounds.copyFrom(object._flattenBounds) : (useSourceCache ? tempBounds.copyFrom(cachedSourceBounds) : object.getLocalBounds(tempBounds));
		var objectClipRect = !flattened ? object._clipRect : null;
		if (objectClipRect != null)
		{
			bounds = bounds.intersection(objectClipRect, tempBounds);
		}

		if (bounds.width <= 0.0 || bounds.height <= 0.0 || object.runtime == null) return;

		var filterScale = object.runtime != null && object.runtime.config != null ? object.runtime.config.contentScaleFactor : 1.0;
		if (filter != null)
		{
			var paddingLeft = filter.getPaddingLeftForScale(filterScale);
			var paddingRight = filter.getPaddingRightForScale(filterScale);
			var paddingTop = filter.getPaddingTopForScale(filterScale);
			var paddingBottom = filter.getPaddingBottomForScale(filterScale);
			if (paddingLeft != 0.0 || paddingRight != 0.0 || paddingTop != 0.0 || paddingBottom != 0.0)
			{
				bounds.x -= paddingLeft;
				bounds.y -= paddingTop;
				bounds.width += paddingLeft + paddingRight;
				bounds.height += paddingTop + paddingBottom;
			}
		}

		extendRectangleToWholePixels(bounds, filterScale);
		if (bounds.width <= 0.0 || bounds.height <= 0.0) return;
		// tempBounds is shared: something filtered or blended that is drawn into the source below reuses it
		var boundsX = bounds.x, boundsY = bounds.y, boundsWidth = bounds.width, boundsHeight = bounds.height;

		var sourceWidth = snappedPixelLength(bounds.width, filterScale);
		var sourceHeight = snappedPixelLength(bounds.height, filterScale);
		if (sourceWidth <= 0 || sourceHeight <= 0) return;

		var screenBounds = transformRectangle(worldTransform, bounds, getRectAtDepth(depth + 16));
		extendRectangleToWholePixels(screenBounds, 1.0);
		var backdropBounds = screenBounds.intersection(currentViewRect, getRectAtDepth(depth + 17));
		if (backdropBounds.width <= 0.0 || backdropBounds.height <= 0.0) return;
		extendRectangleToWholePixels(backdropBounds, 1.0);

		var backdropWidth = snappedPixelLength(backdropBounds.width, 1.0);
		var backdropHeight = snappedPixelLength(backdropBounds.height, 1.0);
		if (backdropWidth <= 0 || backdropHeight <= 0) return;
		#if advanced_stats
		var compositeStartUs = nowUs();
		advancedBlendPassCount++;
		#end

		var compositor = compositeFilter;
		var rawSourceTexture:RenderTexture = null;
		var backdropTexture:RenderTexture = null;
		var sourceTexture:Texture = useSourceCache ? cachedContainer._sourceCacheTexture : null;
		var sourceTranslation = getMatrixAtDepth(depth + 18);
		var finalTransform = getMatrixAtDepth(depth + 19);
		var backdropRect = getRectAtDepth(depth + 20);
		var caughtError:Dynamic = null;
		var sourceRenderTargetPushed:Bool = false;

		try
		{
			backdropTexture = compositor.getCacheTexture(object.runtime, backdropWidth, backdropHeight);
			if (!useSourceCache)
			{
				rawSourceTexture = compositor.getCacheTexture(object.runtime, sourceWidth, sourceHeight);
			}

			finishCompositeBarrier(context);
			#if advanced_stats
			advancedBlendBackdropCopyCount++;
			#end
			// A copy of the target, in its own row order; the composite reads it by fragment position
			backdropTexture.data.topRowFirst = false;
			context.copyCurrentRenderTargetToTexture(backdropTexture, backdropBounds, backdropRect);
			// As are the rectangles by depth, by what is deep enough in it
			var backdropX = backdropRect.x, backdropY = backdropRect.y, copiedWidth = backdropRect.width, copiedHeight = backdropRect.height;

			if (!useSourceCache || filter != null)
			{
				if (rawSourceTexture == null)
				{
					rawSourceTexture = compositor.getCacheTexture(object.runtime, sourceWidth, sourceHeight);
				}

				// Upside down, top row first, as any filter capture: `filter` below gets a top-left origin
				rawSourceTexture.data.topRowFirst = true;
				sourceTranslation.setTo(filterScale, 0.0, 0.0, -filterScale, -boundsX * filterScale, sourceHeight + boundsY * filterScale);
				context.pushRenderTarget(rawSourceTexture.renderTarget, offscreenViewport.setTo(0, 0, sourceWidth, sourceHeight, 1.0), 0x000000, 0.0, true);
				sourceRenderTargetPushed = true;

				if (useSourceCache)
				{
					var sourceTransform = getMatrixAtDepth(depth + 22);
					sourceTransform.setTo(
						filterScale,
						0.0,
						0.0,
						-filterScale,
						(cachedSourceBounds.x - boundsX) * filterScale,
						sourceHeight - (cachedSourceBounds.y - boundsY) * filterScale
					);
					context.drawTexturedQuad(sourceTransform, cachedSourceBounds.width, cachedSourceBounds.height, 1.0, BlendMode.NORMAL, sourceTexture);
					#if telemetry
					recordDirectDrawGroup("source_cache_quad", BlendMode.NORMAL, 1, 4, 6, false, null, sourceTexture, null, "source cache");
					#end
				}
				else
				{
					var previousIgnoredCompositeRoot = ignoredCompositeRoot;
					var previousRenderBlendOverride = object.__renderBlendOverride;
					ignoredCompositeRoot = object;
					object.__renderBlendOverride = BlendMode.NORMAL;
					var outerView = enterTarget(offscreenViewport);
					try
					{
						drawObject(object, context, sourceTranslation, 1.0, depth, true, true);
						leaveTarget(outerView);
					}
					catch (error:Dynamic)
					{
						leaveTarget(outerView);
						ignoredCompositeRoot = previousIgnoredCompositeRoot;
						object.__renderBlendOverride = previousRenderBlendOverride;
						throw error;
					}
					ignoredCompositeRoot = previousIgnoredCompositeRoot;
					object.__renderBlendOverride = previousRenderBlendOverride;
				}

				finishCompositeBarrier(context);
				context.popRenderTarget();
				sourceRenderTargetPushed = false;
				sourceTexture = rawSourceTexture;
			}

			if (filter != null)
			{
				sourceTexture = filter.process(context, object.runtime, rawSourceTexture, sourceWidth, sourceHeight);
				compositor.releaseCacheTexture(rawSourceTexture);
				rawSourceTexture = null;
			}

			compositor.configure(mode, backdropTexture, backdropRect.setTo(backdropX, backdropY, copiedWidth, copiedHeight));
			finalTransform.copyFrom(worldTransform);
			appendTranslation(finalTransform, boundsX, boundsY);
			var finalAlpha = object.alpha > 0.0 ? worldAlpha / object.alpha : worldAlpha;
			context.drawFilteredQuad(finalTransform, boundsWidth, boundsHeight, finalAlpha, BlendMode.NONE, sourceTexture, compositor);
			#if telemetry
			recordDirectDrawGroup("composite_quad", BlendMode.NONE, 1, 4, 6, false, null, sourceTexture, null, "backdrop composite");
			#end
		}
		catch (error:Dynamic)
		{
			caughtError = error;
		}

		compositor.clearBackdrop();
		if (sourceRenderTargetPushed)
		{
			finishCompositeBarrier(context);
			context.popRenderTarget();
		}
		if (filter != null && sourceTexture != null && sourceTexture != rawSourceTexture)
		{
			filter.releaseCacheTexture(sourceTexture);
		}
		if (rawSourceTexture != null)
		{
			compositor.releaseCacheTexture(rawSourceTexture);
		}
		if (backdropTexture != null)
		{
			compositor.releaseCacheTexture(backdropTexture);
		}
		#if advanced_stats
		advancedBlendCompositeUs += nowUs() - compositeStartUs;
		#end
		if (caughtError != null)
		{
			throw caughtError;
		}
	}
	#end

	private function renderObjectContents(object:DisplayObject, context:RenderContext, world:Matrix, worldAlpha:Float, depth:Int, ignoreCurrentFilter:Bool,
			?projection:Projection3D):Void
	{
		// Under everything the object draws, inside its mask and clip rectangle; not again inside its own filter's capture
		var backdropFilter = object._backdropFilter;
		if (backdropFilter != null && !ignoreCurrentFilter && projection == null)
		{
			finishCompositeBarrier(context);
			drawBackdrop(object, backdropFilter, context, world, worldAlpha, depth + 1);
		}

		var renderKind = object._renderKind;
		var projectedSprite:Sprite = renderKind == DisplayObject.KIND_PROJECTED_SPRITE ? cast object : null;
		var flattened = object._flattenTexture != null;
		var filter = !ignoreCurrentFilter && !flattened ? object.filter : null;
		var blendMode = object != ignoredCompositeRoot ? object.blendMode : BlendMode.NORMAL;
		if (projection != null || (projectedSprite != null && !projectedSprite.isFlat))
		{
			filter = null;
			blendMode = BlendMode.NORMAL;
		}

		#if !disable_advanced_compositing
		if (BlendMode.requiresBackdrop(blendMode))
		{
			finishCompositeBarrier(context);
			drawCompositeObject(object, blendMode, filter, context, world, worldAlpha, depth + 1);
			return;
		}
		#end

		if (filter != null)
		{
			finishFilterBarrier(context);
			drawFilteredObject(object, filter, context, world, worldAlpha, depth + 1);
			return;
		}

		if (flattened)
		{
			finishFlattenedSnapshotBarrier(context);
			drawFlattenedSnapshot(object, context, world, worldAlpha, object.__getRenderBlendMode(), depth + 1);
			return;
		}

		var tileMap:TileMap = renderKind == DisplayObject.KIND_TILE_MAP ? cast object : null;
		var tileMapView:TileMapView = renderKind == DisplayObject.KIND_TILE_MAP_VIEW ? cast object : null;
		var canvas:Canvas = renderKind == DisplayObject.KIND_CANVAS ? cast object : null;
		var renderView:RenderView = renderKind == DisplayObject.KIND_RENDER_VIEW ? cast object : null;
		var video:Video = renderKind == DisplayObject.KIND_VIDEO ? cast object : null;
		if (tileMap != null)
		{
			tileMap.__enqueue(batchProcessor, context, world, worldAlpha, currentViewRect, projection);
			return;
		}
		if (tileMapView != null)
		{
			tileMapView.__enqueue(batchProcessor, context, world, worldAlpha, currentViewRect, projection);
			return;
		}
		if (canvas != null)
		{
			canvas.__enqueue(batchProcessor, context, world, worldAlpha, projection);
			return;
		}
		if (renderView != null)
		{
			finishRenderViewBarrier(context);
			var drawn = context.getDrawCallCount();
			renderView.__render(context, world, worldAlpha, resolveRenderViewDirectViewport(renderView, world, worldAlpha, projection));
			batchProcessor.ends.add(BatchEndReason.RENDER_VIEW, context.getDrawCallCount() - drawn);
			#if telemetry
			recordOpaqueDirectDrawGroup("render_view", renderView.__getRenderBlendMode(), 1, "RenderView");
			#end
			finishRenderViewBarrier(context);
			return;
		}
		if (video != null)
		{
			finishVideoBarrier(context);
			var drawn = context.getDrawCallCount();
			video.__render(context, world, worldAlpha, projection);
			batchProcessor.ends.add(BatchEndReason.VIDEO, context.getDrawCallCount() - drawn);
			#if telemetry
			recordOpaqueDirectDrawGroup("video", video.__getRenderBlendMode(), 1, projection != null ? "projected video" : "video");
			#end
			finishVideoBarrier(context);
			return;
		}

		var mesh:Mesh = renderKind == DisplayObject.KIND_MESH ? cast object : null;
		if (mesh != null)
		{
			var meshBatch:MeshBatch = mesh._meshKind == Mesh.KIND_BATCH ? cast mesh : null;
			if (meshBatch != null) prepareMeshBatch(meshBatch, projection);
			if (canUseStandaloneMeshBatchFastPath(meshBatch, projection))
			{
				if (textureUsageObserver != null) textureUsageObserver.observeTexture(meshBatch.material.texture);
				finishStandaloneMeshBarrier(context);
				var drawn = context.getDrawCallCount();
				context.drawStandaloneMeshBatch(meshBatch, world, worldAlpha);
				batchProcessor.ends.add(BatchEndReason.STANDALONE_MESH_BATCH, context.getDrawCallCount() - drawn);
				#if telemetry
				recordDirectDrawGroup("standalone_mesh_batch", meshBatch.__getRenderBlendMode(), meshBatch.getQuadCountEstimate(), meshBatch.numVertices,
					meshBatch.numIndices, false, meshBatch.material, meshBatch.material != null ? meshBatch.material.texture : null, null, "standalone mesh batch");
				#end
			}
			else if (meshBatch != null && meshBatch.__usesPacketMeshes())
			{
				meshBatch.__enqueuePackets(batchProcessor, world, worldAlpha, projection, context);
			}
			else if (projection != null) batchProcessor.addMeshProjected(mesh, world, worldAlpha, projection, context);
			else batchProcessor.addMesh(mesh, world, worldAlpha, context);
		}

		var container:DisplayObjectContainer = (renderKind == DisplayObject.KIND_CONTAINER || renderKind == DisplayObject.KIND_PROJECTED_SPRITE) ? cast object : null;
		if (container != null)
		{
			if (drawSourceCachedContainer(container, context, world, worldAlpha, depth + 1, projection))
			{
				return;
			}

			drawContainerChildren(container, context, world, worldAlpha, depth, projection);
		}
	}

	private inline function drawContainerChildren(container:DisplayObjectContainer, context:RenderContext, world:Matrix, worldAlpha:Float, depth:Int, ?projection:Projection3D):Void
	{
		drawChildren(container.__getChildrenUnsafe(), context, world, worldAlpha, depth + 1, projection);
	}

	/**
		What is drawn from here on is seen only where `mask` has something, until {@link closeMask}. If the mask has a mask itself,
		that cuts too.

		@param parentTransform Where the mask is placed: as a child of what it masks.
		@param object What is masked, placed in `objectTransform`: a rectangle that cuts nothing of it is left out. If `null`, none is.
	**/
	private function openMask(mask:DisplayObject, context:RenderContext, parentTransform:Matrix, depth:Int, projection:Projection3D, object:DisplayObject,
			?objectTransform:Matrix, skipOwnTransform:Bool = false):Void
	{
		masksInHand.push(mask);
		var own = getOwnMask(mask);
		if (own != null)
		{
			var ownProjection = placeInMask(mask, parentTransform, depth, projection);
			openMask(own, context, getMatrixAtDepth(depth), depth + 1, ownProjection, object, objectTransform, skipOwnTransform);
		}

		var way = MaskWay.NOTHING;
		var bounds = getRectangularMaskBounds(mask, parentTransform, depth, projection, tempMaskBounds);
		if (bounds != null)
		{
			if (object == null || !cutsNothing(bounds, object, objectTransform, skipOwnTransform, projection))
			{
				way = MaskWay.CLIP;
				finishMaskBarrier(context);
				context.pushClipRect(bounds);
			}
		}
		else
		{
			finishMaskBarrier(context);
			if (context.canUseIsolatedMaskFastPath()) bounds = getIsolatedMaskBounds(mask, parentTransform, depth, projection, tempMaskBounds);
			if (bounds != null)
			{
				way = MaskWay.ISOLATED;
				context.pushClipRect(bounds);
				context.beginIsolatedMask();
				drawMaskTree(mask, context, parentTransform, 1.0, depth, projection, true);
				finishMaskBarrier(context);
				context.activateIsolatedMask();
			}
			else
			{
				way = MaskWay.NESTED;
				context.beginMask();
				drawMaskTree(mask, context, parentTransform, 1.0, depth, projection, true);
				finishMaskBarrier(context);
				context.activateMask();
			}
		}
		maskWays.push(way);
		masksOfMasks.push(own);
		masksInHand.pop();
	}

	/** Takes back what {@link openMask} did with the same. */
	private function closeMask(mask:DisplayObject, context:RenderContext, parentTransform:Matrix, depth:Int, projection:Projection3D):Void
	{
		masksInHand.push(mask);
		var own = masksOfMasks.pop();
		switch (maskWays.pop())
		{
			case MaskWay.CLIP:
				finishMaskBarrier(context);
				context.popClipRect();
			case MaskWay.ISOLATED:
				finishMaskBarrier(context);
				context.endIsolatedMask();
				context.popClipRect();
			case MaskWay.NESTED:
				finishMaskBarrier(context);
				context.deactivateMask();
				drawMaskTree(mask, context, parentTransform, 1.0, depth, projection, true);
				finishMaskBarrier(context);
				context.endMask();
			case _:
		}
		if (own != null)
		{
			var ownProjection = placeInMask(mask, parentTransform, depth, projection);
			closeMask(own, context, getMatrixAtDepth(depth), depth + 1, ownProjection);
		}
		masksInHand.pop();
	}

	/** The mask of something that is, or is in, a mask. What is flattened was masked when it was. */
	private inline function getOwnMask(object:DisplayObject):DisplayObject
	{
		var own = object._flattenTexture == null ? object.mask : null;
		return own == null || masksInHand.indexOf(own) >= 0 ? null : own;
	}

	/** Puts where the mask's own content is in the matrix for `depth`. @return How that is projected, if it is. */
	private function placeInMask(object:DisplayObject, parentTransform:Matrix, depth:Int, projection:Projection3D):Projection3D
	{
		var world = getMatrixAtDepth(depth);
		var projectedSprite:Sprite = object._renderKind == DisplayObject.KIND_PROJECTED_SPRITE ? cast object : null;
		if (projectedSprite == null || projectedSprite.isFlat)
		{
			object.__copyConcatenatedMatrix(parentTransform, world);
			return projection;
		}
		world.identity();
		return projection == null
			? getProjectionAtDepth(depth).configureRoot(projectedSprite, parentTransform)
			: getProjectionAtDepth(depth).configureNested(projectedSprite, projection, parentTransform);
	}

	/**
		A part of a mask that has a mask of its own. Only what that shows of it counts, but that can't be told in the shape that the
		other parts are drawn into: it is drawn into a texture first, which then is that part.
	**/
	private function drawMaskedPart(object:DisplayObject, context:RenderContext, parentTransform:Matrix, depth:Int, projection:Projection3D):Void
	{
		var x = 0.0, y = 0.0, right = currentViewRect.width, bottom = currentViewRect.height;
		var into = getMatrixAtDepth(depth);
		// In space, it is drawn where it is on the target
		if (projection == null && object._renderKind != DisplayObject.KIND_PROJECTED_SPRITE)
		{
			object.__copyConcatenatedMatrix(parentTransform, into);
			var bounds = transformRectangle(into, object.getLocalBounds(getRectAtDepth(depth)), getRectAtDepth(depth));
			x = Math.max(x, Math.ffloor(bounds.x));
			y = Math.max(y, Math.ffloor(bounds.y));
			right = Math.min(right, Math.fceil(bounds.right));
			bottom = Math.min(bottom, Math.fceil(bounds.bottom));
		}
		var width = Math.ceil(right - x), height = Math.ceil(bottom - y);
		if (width <= 0 || height <= 0) return;

		into.copyFrom(parentTransform);
		into.tx -= x;
		into.ty -= y;
		finishMaskBarrier(context);
		if (maskTextures == null) maskTextures = new FragmentFilter();
		var texture = maskTextures.getCacheTexture(maskRuntime, width, height);
		texture.data.topRowFirst = false;
		context.pushRenderTarget(texture.renderTarget, offscreenViewport.setTo(0, 0, width, height, 1.0), 0x000000, 0.0, true);
		var outerView = enterTarget(offscreenViewport);
		openMask(object, context, into, depth + 1, projection, null);
		var all = getMatrixAtDepth(depth + 1);
		all.identity();
		context.drawTexturedQuad(all, width, height, 1.0, BlendMode.NORMAL, Texture.sharedWhitePixel());
		closeMask(object, context, into, depth + 1, projection);
		leaveTarget(outerView);
		context.popRenderTarget();
		into.setTo(1.0, 0.0, 0.0, 1.0, x, y);
		context.drawTexturedQuad(into, width, height, 1.0, BlendMode.NORMAL, texture);
		maskTextures.releaseCacheTexture(texture);
		#if telemetry
		recordDirectDrawGroup("masked_part", BlendMode.NORMAL, 1, 4, 6, false, null, texture, null, "part of a mask with a mask of its own");
		#end
	}

	#if telemetry
	private function drawMaskTree(object:DisplayObject, context:RenderContext, parentTransform:Matrix, parentAlpha:Float, depth:Int, ?projection:Projection3D,
			ownMaskOpen:Bool = false):Void
	{
		if (!telemetryDetailCaptureEnabled)
		{
			drawMaskTreeUnrecorded(object, context, parentTransform, parentAlpha, depth, projection, ownMaskOpen);
			return;
		}
		telemetryCapture.pushObject(object, depth);
		try
		{
			drawMaskTreeUnrecorded(object, context, parentTransform, parentAlpha, depth, projection, ownMaskOpen);
		}
		catch (error:Dynamic)
		{
			telemetryCapture.popObject();
			throw error;
		}
		telemetryCapture.popObject();
	}

	private function drawMaskTreeUnrecorded(object:DisplayObject, context:RenderContext, parentTransform:Matrix, parentAlpha:Float, depth:Int, projection:Projection3D,
			ownMaskOpen:Bool):Void
	#else
	private function drawMaskTree(object:DisplayObject, context:RenderContext, parentTransform:Matrix, parentAlpha:Float, depth:Int, ?projection:Projection3D,
			ownMaskOpen:Bool = false):Void
	#end
	{
		if (!object.visible || object.alpha <= 0.0) return;
		// Without a runtime there is nothing to draw it into, as for a filter
		if (!ownMaskOpen && maskRuntime != null && getOwnMask(object) != null)
		{
			drawMaskedPart(object, context, parentTransform, depth, projection);
			return;
		}
		var flattened = object._flattenTexture != null;

		var world = getMatrixAtDepth(depth);
		var renderKind = object._renderKind;
		var activeProjection = placeInMask(object, parentTransform, depth, projection);
		if (renderKind == DisplayObject.KIND_PROJECTED_SPRITE)
		{
			var projectedSprite:Sprite = cast object;
			if (!projectedSprite.isFlat && activeProjection.shouldCull(projectedSprite.cullMode)) return;
		}

		var worldAlpha = parentAlpha * object.alpha;
		var clipRect = !flattened ? object._clipRect : null;
		if (clipRect != null)
		{
			finishClipRectBarrier(context);
			context.pushClipRect(activeProjection != null ? activeProjection.transformRectangle(world, clipRect, getRectAtDepth(depth)) : transformRectangle(world, clipRect, getRectAtDepth(depth)));
		}

		if (flattened)
		{
			finishFlattenedSnapshotBarrier(context);
			drawFlattenedSnapshot(object, context, world, worldAlpha, BlendMode.NORMAL, depth + 1);
			if (clipRect != null)
			{
				finishClipRectBarrier(context);
				context.popClipRect();
			}
			return;
		}

		var tileMap:TileMap = renderKind == DisplayObject.KIND_TILE_MAP ? cast object : null;
		var tileMapView:TileMapView = renderKind == DisplayObject.KIND_TILE_MAP_VIEW ? cast object : null;
		var canvas:Canvas = renderKind == DisplayObject.KIND_CANVAS ? cast object : null;
		var renderView:RenderView = renderKind == DisplayObject.KIND_RENDER_VIEW ? cast object : null;
		var video:Video = renderKind == DisplayObject.KIND_VIDEO ? cast object : null;
		if (tileMap != null)
		{
			tileMap.__enqueue(batchProcessor, context, world, worldAlpha, currentViewRect, activeProjection);
		}
		else if (tileMapView != null)
		{
			tileMapView.__enqueue(batchProcessor, context, world, worldAlpha, currentViewRect, activeProjection);
		}
		else if (canvas != null)
		{
			canvas.__enqueue(batchProcessor, context, world, worldAlpha, activeProjection);
		}
		else if (renderView != null)
		{
			finishRenderViewBarrier(context);
			var drawn = context.getDrawCallCount();
			renderView.__render(context, world, worldAlpha);
			batchProcessor.ends.add(BatchEndReason.RENDER_VIEW, context.getDrawCallCount() - drawn);
			#if telemetry
			recordOpaqueDirectDrawGroup("render_view", renderView.__getRenderBlendMode(), 1, "RenderView");
			#end
			finishRenderViewBarrier(context);
		}
		else if (video != null)
		{
			finishVideoBarrier(context);
			var drawn = context.getDrawCallCount();
			video.__render(context, world, worldAlpha, activeProjection);
			batchProcessor.ends.add(BatchEndReason.VIDEO, context.getDrawCallCount() - drawn);
			#if telemetry
			recordOpaqueDirectDrawGroup("video", video.__getRenderBlendMode(), 1, activeProjection != null ? "projected video" : "video");
			#end
			finishVideoBarrier(context);
		}

		var mesh:Mesh = renderKind == DisplayObject.KIND_MESH ? cast object : null;
		if (mesh != null)
		{
			var meshBatch:MeshBatch = mesh._meshKind == Mesh.KIND_BATCH ? cast mesh : null;
			if (meshBatch != null) prepareMeshBatch(meshBatch, activeProjection);
			if (canUseStandaloneMeshBatchFastPath(meshBatch, activeProjection))
			{
				if (textureUsageObserver != null) textureUsageObserver.observeTexture(meshBatch.material.texture);
				finishStandaloneMeshBarrier(context);
				var drawn = context.getDrawCallCount();
				context.drawStandaloneMeshBatch(meshBatch, world, worldAlpha);
				batchProcessor.ends.add(BatchEndReason.STANDALONE_MESH_BATCH, context.getDrawCallCount() - drawn);
				#if telemetry
				recordDirectDrawGroup("standalone_mesh_batch", meshBatch.__getRenderBlendMode(), meshBatch.getQuadCountEstimate(), meshBatch.numVertices,
					meshBatch.numIndices, activeProjection != null, meshBatch.material, meshBatch.material != null ? meshBatch.material.texture : null, null,
					"standalone mesh batch");
				#end
			}
			else if (meshBatch != null && meshBatch.__usesPacketMeshes())
			{
				meshBatch.__enqueuePackets(batchProcessor, world, worldAlpha, activeProjection, context);
			}
			else if (activeProjection != null) batchProcessor.addMeshProjected(mesh, world, worldAlpha, activeProjection, context);
			else batchProcessor.addMesh(mesh, world, worldAlpha, context);
		}

		var container:DisplayObjectContainer = (renderKind == DisplayObject.KIND_CONTAINER || renderKind == DisplayObject.KIND_PROJECTED_SPRITE) ? cast object : null;
		if (container != null)
		{
			if (drawSourceCachedContainer(container, context, world, worldAlpha, depth + 1, activeProjection, true))
			{
				if (clipRect != null)
				{
					finishClipRectBarrier(context);
					context.popClipRect();
				}
				return;
			}

			var children = container.__getChildrenUnsafe();
			var childIndex = 0;
			var childCount = children.length;
			while (childIndex < childCount)
			{
				var child = children[childIndex];
				// What masks something else isn't seen itself, in a mask as anywhere
				if (!child.__isAssignedMask()) drawMaskTree(child, context, world, worldAlpha, depth + 1, activeProjection);
				childIndex++;
			}
		}

		if (clipRect != null)
		{
			finishClipRectBarrier(context);
			context.popClipRect();
		}
	}

	#if telemetry
	private inline function beginTelemetryFrame():Void
	{
		if (!telemetryDetailCaptureEnabled)
		{
			stats.batchGroups.resize(0);
			batchProcessor.endTelemetryCapture();
			return;
		}
		telemetryCapture.reset();
		batchProcessor.beginTelemetryCapture(telemetryCapture);
	}

	private inline function finalizeTelemetryFrame():Void
	{
		if (telemetryDetailCaptureEnabled)
		{
			stats.batchGroups = telemetryCapture.copyGroups();
			batchProcessor.endTelemetryCapture();
		}
		else
		{
			stats.batchGroups.resize(0);
		}
	}

	private inline function recordDirectDrawGroup(kind:String, blendMode:BlendMode, quadCount:Int, vertexCount:Int, indexCount:Int, projected:Bool,
			material:Material, ?texture:Texture, ?textures:Array<Texture>, ?detail:String):Void
	{
		if (telemetryCapture == null || !telemetryDetailCaptureEnabled) return;
		var textureItems:Array<gx.rendering._internal.RenderBatchTextureTelemetry> = [];
		if (textures != null)
		{
			for (candidate in textures)
			{
				var info = RenderTelemetryCapture.captureTexture(candidate);
				if (info != null) textureItems.push(info);
			}
		}
		else if (texture != null)
		{
			var info = RenderTelemetryCapture.captureTexture(texture);
			if (info != null) textureItems.push(info);
		}
		telemetryCapture.recordDirectGroup(kind, "DIRECT", blendMode, quadCount, vertexCount, indexCount, projected,
			RenderTelemetryCapture.describeMaterial(material), textureItems.length, textureItems.length, null, textureItems, detail);
	}

	private inline function recordOpaqueDirectDrawGroup(kind:String, blendMode:BlendMode, quadCount:Int, detail:String):Void
	{
		if (telemetryCapture == null || !telemetryDetailCaptureEnabled) return;
		telemetryCapture.recordDirectGroup(kind, "DIRECT", blendMode, quadCount, quadCount * 4, quadCount * 6, false, "opaque", 0, 0, null, [], detail);
	}

	private static function describeClassInstance(value:Dynamic, fallback:String):String
	{
		if (value == null) return fallback;
		var cls = Type.getClass(value);
		var className = cls != null ? Type.getClassName(cls) : null;
		if (className == null || className.length == 0) return fallback;
		var lastDot = className.lastIndexOf(".");
		return lastDot >= 0 ? className.substr(lastDot + 1) : className;
	}
	#end

	private inline function getMatrixAtDepth(depth:Int):Matrix
	{
		while (matrixStack.length <= depth)
		{
			matrixStack.push(new Matrix());
		}

		return matrixStack[depth];
	}

	private inline function getPointAtDepth(depth:Int):Point
	{
		while (pointStack.length <= depth)
		{
			pointStack.push(new Point());
		}

		return pointStack[depth];
	}

	private inline function getRectAtDepth(depth:Int):Rectangle
	{
		while (rectStack.length <= depth)
		{
			rectStack.push(new Rectangle());
		}

		return rectStack[depth];
	}

	private inline function getProjectionAtDepth(depth:Int):Projection3D
	{
		while (projectionStack.length <= depth)
		{
			projectionStack.push(new Projection3D());
		}

		return projectionStack[depth];
	}

	private inline function prependMatrix(parent:Matrix, child:Matrix):Void
	{
		var a = child.a;
		var b = child.b;
		var c = child.c;
		var d = child.d;
		var tx = child.tx;
		var ty = child.ty;

		child.setTo(
			parent.a * a + parent.c * b,
			parent.b * a + parent.d * b,
			parent.a * c + parent.c * d,
			parent.b * c + parent.d * d,
			parent.a * tx + parent.c * ty + parent.tx,
			parent.b * tx + parent.d * ty + parent.ty
		);
	}

	private inline function appendTranslation(matrix:Matrix, x:Float, y:Float):Void
	{
		matrix.tx += matrix.a * x + matrix.c * y;
		matrix.ty += matrix.b * x + matrix.d * y;
	}

	private function drawFlattenedSnapshot(object:DisplayObject, context:RenderContext, worldTransform:Matrix, worldAlpha:Float, blendMode:BlendMode, depth:Int):Void
	{
		var flattenTexture = object._flattenTexture;
		if (flattenTexture == null) return;

		var flattenBounds = object._flattenBounds;
		if (flattenBounds.width <= 0.0 || flattenBounds.height <= 0.0) return;

		var finalTransform = getMatrixAtDepth(depth);
		finalTransform.copyFrom(worldTransform);
		appendTranslation(finalTransform, flattenBounds.x, flattenBounds.y);
		batchProcessor.addTexturedQuad(flattenTexture, finalTransform, flattenBounds.width, flattenBounds.height, worldAlpha, blendMode, context);
	}

	/**
	 * `object`'s local bounds, grown to hold what the filters of its descendants draw outside their own bounds (a
	 * glow, a shadow), as OpenFL's cached bitmaps do: a capture or source cache of the content alone cuts that off.
	 * With `cover`, what is outside that local rectangle doesn't matter, so content that covers it isn't measured further.
	 */
	private function getFilteredContentBounds(object:DisplayObject, out:Rectangle, ?cover:Rectangle):Rectangle
	{
		if (cover != null && (cover.width <= 0.0 || cover.height <= 0.0)) cover = null;
		var container:DisplayObjectContainer = Std.downcast(object, DisplayObjectContainer);
		if (container != null && cover != null) container.__getLocalBoundsCovering(cover, out);
		else object.getLocalBounds(out);
		if (container != null && (cover == null || !out.containsRect(cover)))
		{
			var scale = object.runtime != null && object.runtime.config != null ? object.runtime.config.contentScaleFactor : 1.0;
			growByDescendantFilters(container, container, scale, out);
		}
		return out;
	}

	private function growByDescendantFilters(root:DisplayObject, node:DisplayObjectContainer, scale:Float, out:Rectangle):Void
	{
		for (child in node.__getChildrenUnsafe())
		{
			if (child == null || !child.visible) continue;
			var filter = child.filter;
			if (filter != null)
			{
				var reach = child.getLocalBounds(filterReachScratch);
				if (reach.width > 0.0 && reach.height > 0.0)
				{
					var left = filter.getPaddingLeftForScale(scale), top = filter.getPaddingTopForScale(scale);
					reach.setTo(reach.x - left, reach.y - top, reach.width + left + filter.getPaddingRightForScale(scale),
						reach.height + top + filter.getPaddingBottomForScale(scale));
					var grown = transformRectangle(child.getTransformationMatrix(root, filterMatrixScratch), reach, filterBoundsScratch);
					if (out.width <= 0.0 || out.height <= 0.0) out.copyFrom(grown);
					else
					{
						var right = Math.max(out.right, grown.right), bottom = Math.max(out.bottom, grown.bottom);
						out.setTo(Math.min(out.x, grown.x), Math.min(out.y, grown.y), 0.0, 0.0);
						out.width = right - out.x;
						out.height = bottom - out.y;
					}
				}
			}
			var container:DisplayObjectContainer = Std.downcast(child, DisplayObjectContainer);
			if (container != null) growByDescendantFilters(root, container, scale, out);
		}
	}

	private function transformRectangle(transform:Matrix, rect:Rectangle, out:Rectangle):Rectangle
	{
		var topLeft = transform.transformPoint(rect.x, rect.y, getPointAtDepth(0));
		var topRight = transform.transformPoint(rect.right, rect.y, getPointAtDepth(1));
		var bottomRight = transform.transformPoint(rect.right, rect.bottom, getPointAtDepth(2));
		var bottomLeft = transform.transformPoint(rect.x, rect.bottom, getPointAtDepth(3));

		var minX = Math.min(Math.min(topLeft.x, topRight.x), Math.min(bottomRight.x, bottomLeft.x));
		var minY = Math.min(Math.min(topLeft.y, topRight.y), Math.min(bottomRight.y, bottomLeft.y));
		var maxX = Math.max(Math.max(topLeft.x, topRight.x), Math.max(bottomRight.x, bottomLeft.x));
		var maxY = Math.max(Math.max(topLeft.y, topRight.y), Math.max(bottomRight.y, bottomLeft.y));
		return out.setTo(minX, minY, maxX - minX, maxY - minY);
	}

	private function getRectangularMaskBounds(mask:DisplayObject, parentTransform:Matrix, depth:Int, ?projection:Projection3D, ?out:Rectangle):Rectangle
	{
		if (projection != null || mask == null || !mask.visible || mask.alpha <= 0.0) return null;
		if (mask._clipRect != null || mask._renderKind != DisplayObject.KIND_MESH) return null;
		if (out == null) out = tempMaskBounds;

		var mesh:Mesh = cast mask;
		var material = mesh.material;
		if (material == null || material.texture != null) return null;
		if (!mesh.supportsFastQuadRendering()) return null;

		var world = getMatrixAtDepth(depth);
		mask.__copyConcatenatedMatrix(parentTransform, world);
		if (!isAxisAlignedMaskTransform(world)) return null;

		var maskBounds = mask.getLocalBounds(out);
		if (maskBounds.width <= 0.0 || maskBounds.height <= 0.0) return null;

		maskBounds = transformRectangle(world, maskBounds, out);
		return maskBounds.width > 0.0 && maskBounds.height > 0.0 ? maskBounds : null;
	}

	private function getIsolatedMaskBounds(mask:DisplayObject, parentTransform:Matrix, depth:Int, ?projection:Projection3D, ?out:Rectangle):Rectangle
	{
		if (projection != null || mask._renderKind == DisplayObject.KIND_PROJECTED_SPRITE) return null;
		if (out == null) out = tempMaskBounds;

		var maskBounds = mask.getLocalBounds(out);
		if (maskBounds.width <= 0.0 || maskBounds.height <= 0.0) return null;

		var world = getMatrixAtDepth(depth);
		mask.__copyConcatenatedMatrix(parentTransform, world);
		maskBounds = transformRectangle(world, maskBounds, out);
		// Its own clip is turned by itself, as it is when the mask is drawn: what they have in common would be cut tighter
		if (mask._clipRect != null) maskBounds = maskBounds.intersection(transformRectangle(world, mask._clipRect, getRectAtDepth(depth)), out);
		return maskBounds.width > 0.0 && maskBounds.height > 0.0 ? maskBounds : null;
	}

	private inline function isAxisAlignedMaskTransform(matrix:Matrix):Bool
	{
		return (isNearZero(matrix.a) && isNearZero(matrix.d)) || (isNearZero(matrix.b) && isNearZero(matrix.c));
	}

	private function resolveRenderViewDirectViewport(renderView:RenderView, world:Matrix, worldAlpha:Float, ?projection:Projection3D):Viewport
	{
		if (renderView == null || !renderView.__wantsDirectRender() || !renderView.directSupported) return null;
		if (projection != null) return null;
		if (renderView.__getRenderBlendMode() != BlendMode.NORMAL) return null;
		if (!isNearZero(world.b) || !isNearZero(world.c)) return null;
		if (world.a <= 0.0 || world.d <= 0.0) return null;
		if (!isNearZero(world.a - world.d)) return null;
		if (!isNearZero(worldAlpha - 1.0)) return null;
		if (renderView.viewWidth <= 0.0 || renderView.viewHeight <= 0.0) return null;
		if (activeViewport.width <= 0 || activeViewport.height <= 0) return null;

		var pixelX = activeViewport.x + Std.int(Math.floor(world.tx));
		var pixelWidth = Std.int(Math.ceil(renderView.viewWidth * world.a));
		var pixelHeight = Std.int(Math.ceil(renderView.viewHeight * world.d));
		var pixelY = activeViewport.y + activeViewport.height - Std.int(Math.ceil(world.ty + renderView.viewHeight * world.d));
		if (pixelWidth <= 0 || pixelHeight <= 0) return null;
		if (pixelX < activeViewport.x || pixelY < activeViewport.y) return null;
		if (pixelX + pixelWidth > activeViewport.x + activeViewport.width) return null;
		if (pixelY + pixelHeight > activeViewport.y + activeViewport.height) return null;
		return renderViewViewport.setTo(pixelX, pixelY, pixelWidth, pixelHeight, activeViewport.pixelRatio);
	}

	private inline function isNearZero(value:Float, epsilon:Float = 0.0001):Bool
	{
		return Math.abs(value) <= epsilon;
	}

	private inline function extendRectangleToWholePixels(rect:Rectangle, scaleFactor:Float):Void
	{
		if (rect == null || scaleFactor <= 0.0) return;

		var left = Math.floor(rect.x * scaleFactor) / scaleFactor;
		var top = Math.floor(rect.y * scaleFactor) / scaleFactor;
		var right = Math.ceil(rect.right * scaleFactor) / scaleFactor;
		var bottom = Math.ceil(rect.bottom * scaleFactor) / scaleFactor;
		rect.setTo(left, top, right - left, bottom - top);
	}

	private inline function snappedPixelLength(length:Float, scaleFactor:Float):Int
	{
		if (scaleFactor <= 0.0) return Math.ceil(length);
		var pixels = Math.round(length * scaleFactor);
		return pixels > 0 ? pixels : 1;
	}

	private inline function canReuseScene(sceneRevision:Int, viewport:Viewport, hostTransform:Matrix):Bool
	{
		return sceneRevision == lastRenderedSceneRevision
			&& matricesEqual(hostTransform, lastRenderedHostTransform)
			&& viewportEquals(viewport, lastRenderedViewport);
	}

	private inline function copyViewport(target:Viewport, source:Viewport):Void
	{
		target.x = source.x;
		target.y = source.y;
		target.width = source.width;
		target.height = source.height;
		target.pixelRatio = source.pixelRatio;
	}

	private inline function matricesEqual(left:Matrix, right:Matrix):Bool
	{
		return left.a == right.a
			&& left.b == right.b
			&& left.c == right.c
			&& left.d == right.d
			&& left.tx == right.tx
			&& left.ty == right.ty;
	}

	private inline function viewportEquals(left:Viewport, right:Viewport):Bool
	{
		return left.x == right.x
			&& left.y == right.y
			&& left.width == right.width
			&& left.height == right.height
			&& left.pixelRatio == right.pixelRatio;
	}

	private static inline function nowUs():Float
	{
		return TimeTools.nowMicroseconds();
	}

	#if advanced_stats
	private inline function resetAdvancedBlendMetrics():Void
	{
		advancedBlendPassCount = 0;
		advancedBlendBackdropCopyCount = 0;
		advancedBlendCompositeUs = 0.0;
	}

	private inline function applyAdvancedBlendMetrics(target:RenderPhaseMetrics):Void
	{
		target.advancedBlendPassCount = advancedBlendPassCount;
		target.advancedBlendBackdropCopyCount = advancedBlendBackdropCopyCount;
		target.advancedBlendCompositeUs = advancedBlendCompositeUs;
	}
	#end
}

/** A draw that waits while something is drawn into another target. */
private final class OuterDraw
{
	public var matrixStack:Array<Matrix> = [];
	public var rectStack:Array<Rectangle> = [];
	public var projectionStack:Array<Projection3D> = [];
	public var pointStack:Array<Point> = [];
	public var views:Array<DrawView> = [new DrawView()];
	public var viewDepth:Int = 0;
	public var maskWays:Array<MaskWay> = [];
	public var masksOfMasks:Array<DisplayObject> = [];
	public var masksInHand:Array<DisplayObject> = [];
	public var maskRuntime:GraphaxeRuntime;
	public final viewRect:Rectangle = new Rectangle();
	public final viewport:Viewport = new Viewport();

	public function new() {}
}

/** How an open mask cuts. */
private enum abstract MaskWay(Int)
{
	/** It doesn't: all that is masked is in it. */
	var NOTHING = 0;
	/** It is a rectangle, and clips. */
	var CLIP = 1;
	/** It is the only one in the stencil, which is cleared after it. */
	var ISOLATED = 2;
	/** It is in the stencil with others, and is drawn once more to take it out. */
	var NESTED = 3;
}
