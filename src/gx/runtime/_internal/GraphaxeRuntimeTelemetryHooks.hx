package gx.runtime._internal;

import gx.rendering.Painter;
import gx.rendering.RenderContext;
import gx.rendering.RenderStats;
import gx.runtime.GraphaxeRuntime;
import gx.runtime.UpdatePhaseMetrics;

@:dox(hide)
#if telemetry
class GraphaxeRuntimeTelemetryHooks
{
	private static inline final DETAIL_FRAME_INTERVAL:Int = 30;

	private var renderTelemetryFrameIndex:Int = 0;
	private var lastLinkStatsFrame:Int = -1;
	private var router:gx.telemetry._internal.TelemetryRouter;

	public function new() {}

	public inline function bootstrap(runtime:GraphaxeRuntime):Void
	{
		gx.telemetry._internal.TelemetryBootstrap.configureRuntime(runtime);
	}

	public inline function prepareFrame(runtime:GraphaxeRuntime, painter:Painter):Void
	{
		#if crossbyte
		#if (cpp && telemetry_cpu)
		gx.telemetry._internal.native.HxcppSampler.applyOptions(gx.telemetry._internal.link.ProfilerLink.instance);
		gx.telemetry._internal.native.HxcppSampler.beginOwnWork();
		#end
		gx.telemetry._internal.link.ProfilerLink.instance.pump();
		#if (cpp && telemetry_cpu)
		gx.telemetry._internal.native.HxcppSampler.endOwnWork();
		#end
		var linkWantsDetail = gx.telemetry._internal.link.ProfilerLink.instance.detailEveryFrame;
		#else
		var linkWantsDetail = false;
		#end
		if (painter == null) return;
		if (router != null && gx.telemetry._internal.PrimaryRuntime.claim(router))
		{
			gx.telemetry._internal.ZoneRecorder.setActive(router.hasSinks());
		}
		// The frame index only advances while something consumes telemetry, so without this check
		// detail capture would run on every frame of a build nobody is profiling.
		var hasConsumers = (router != null && router.hasSinks())
			|| (runtime != null && runtime.hasEventListener(gx.events.RenderTelemetryEvent.FRAME));
		painter.setTelemetryDetailCapture(hasConsumers && (shouldCaptureTelemetryDetailFrame() || linkWantsDetail));
	}

	/**
	 * Emits this frame's zones once `runtime.render` has closed, so the record holds the frame's whole update and
	 * render. (Taken inside the render, the outer zones would land in the next frame's record.)
	 */
	public inline function finishFrameZones(runtime:GraphaxeRuntime):Void
	{
		if (router == null || !router.hasSinks()) return;
		#if (cpp && telemetry_cpu)
		gx.telemetry._internal.native.HxcppSampler.beginOwnWork();
		#end
		router.emitZones(renderTelemetryFrameIndex);
		#if (cpp && telemetry_cpu)
		gx.telemetry._internal.native.HxcppSampler.endOwnWork();
		#end
	}

	/** Runs after `dispatchFrame` on every render: link statistics, then sends the frame's buffered records. */
	public inline function endFrame(runtime:GraphaxeRuntime):Void
	{
		#if crossbyte
		var link = gx.telemetry._internal.link.ProfilerLink.instance;
		#if (cpp && telemetry_cpu)
		gx.telemetry._internal.native.HxcppSampler.beginOwnWork();
		// Without a primary every runtime drains the sampler (the data is discarded, memory stays bounded);
		// once there is one, only it does, and only it sends.
		var owner = gx.telemetry._internal.PrimaryRuntime.owner;
		if (owner == null || owner == router)
		{
			gx.telemetry._internal.native.HxcppSampler.collect(link, router, renderTelemetryFrameIndex);
		}
		#end
		if (router != null && gx.telemetry._internal.PrimaryRuntime.owner == router && router.hasSinks()
			&& renderTelemetryFrameIndex % gx.telemetry._internal.link.ProfilerWire.LINK_STATS_INTERVAL_FRAMES == 0
			&& renderTelemetryFrameIndex != lastLinkStatsFrame)
		{
			// The index does not advance while nothing consumes telemetry; without the last check the same
			// statistics record would repeat every frame.
			lastLinkStatsFrame = renderTelemetryFrameIndex;
			router.emit("runtime", "link", gx.utils.TimeTools.nowMicroseconds(), link.statsPayload(), renderTelemetryFrameIndex);
		}
		link.flushFrame();
		#if (cpp && telemetry_cpu)
		gx.telemetry._internal.native.HxcppSampler.endOwnWork();
		#end
		#end
	}

	public inline function dispatchFrame(runtime:GraphaxeRuntime, context:RenderContext, stats:RenderStats, updateMetrics:UpdatePhaseMetrics,
			dispatchEventCallback:Dynamic->Void):Void
	{
		var activeRouter = router;
		var hasRouterSinks = activeRouter != null && activeRouter.hasSinks();
		var hasFrameListeners = runtime != null && runtime.hasEventListener(gx.events.RenderTelemetryEvent.FRAME);
		var gpuTimed:gx.rendering._internal.IGpuTimedContext = Std.isOfType(context, gx.rendering._internal.IGpuTimedContext) ? cast context : null;
		if (stats == null || (!hasRouterSinks && !hasFrameListeners) || runtime == null || context == null)
		{
			if (gpuTimed != null) gpuTimed.timeGpu(false);
			return;
		}

		renderTelemetryFrameIndex++;
		if (gpuTimed != null)
		{
			gpuTimed.endGpuFrame(renderTelemetryFrameIndex);
			gpuTimed.timeGpu(true);
		}
		#if (cpp && telemetry_cpu)
		gx.telemetry._internal.native.HxcppSampler.beginOwnWork();
		#end
		var event = new gx.events.RenderTelemetryEvent(
			runtime,
			renderTelemetryFrameIndex,
			gx.utils.TimeTools.nowMicroseconds(),
			stats,
			updateMetrics,
			context.getDetectedGraphicsProfile(),
			context.getResolvedGraphicsProfile(),
			context.getGraphicsProfileSummary(),
			context.getGPUBackend(),
			context.getMaxBatchTextureSlots(),
			context.getProfileTextureSlotCap(),
			context.getReportedTextureSlots(),
			context.supportsTextureArrays(),
			context.supportsParticleInstancing(),
			context.getTextureArraySupportReason()
		);
		var gpuTimes = gpuTimed != null ? gpuTimed.takeGpuTimes() : null;
		if (hasRouterSinks) activeRouter.emitFrame(event, gpuTimes);
		#if (cpp && telemetry_cpu)
		gx.telemetry._internal.native.HxcppSampler.endOwnWork();
		#end
		if (hasFrameListeners && dispatchEventCallback != null) dispatchEventCallback(event);
	}

	public inline function getTelemetry(runtime:GraphaxeRuntime):gx.telemetry.RuntimeTelemetry
	{
		if (router == null) router = new gx.telemetry._internal.TelemetryRouter(runtime);
		return router;
	}

	public inline function getFrameIndex():Int
	{
		return renderTelemetryFrameIndex;
	}

	public inline function close(runtime:GraphaxeRuntime):Void
	{
		// Close the router first so session_end reaches every sink, including the bootstrap's browser sink.
		if (router != null)
		{
			router.close();
			router = null;
		}
		gx.telemetry._internal.TelemetryBootstrap.releaseRuntime(runtime);
	}

	private inline function shouldCaptureTelemetryDetailFrame():Bool
	{
		return renderTelemetryFrameIndex == 0 || ((renderTelemetryFrameIndex + 1) % DETAIL_FRAME_INTERVAL) == 0;
	}
}
#else
class GraphaxeRuntimeTelemetryHooks
{
	public function new() {}

	public inline function bootstrap(runtime:GraphaxeRuntime):Void {}

	public inline function prepareFrame(runtime:GraphaxeRuntime, painter:Painter):Void {}

	public inline function endFrame(runtime:GraphaxeRuntime):Void {}

	public inline function finishFrameZones(runtime:GraphaxeRuntime):Void {}

	public inline function dispatchFrame(runtime:GraphaxeRuntime, context:RenderContext, stats:RenderStats, updateMetrics:UpdatePhaseMetrics,
			dispatchEventCallback:Dynamic->Void):Void {}

	public inline function close(runtime:GraphaxeRuntime):Void {}
}
#end
