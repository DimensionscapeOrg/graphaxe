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
	private var router:gx.telemetry._internal.TelemetryRouter;

	public function new() {}

	public inline function bootstrap(runtime:GraphaxeRuntime):Void
	{
		gx.telemetry._internal.TelemetryBootstrap.configureRuntime(runtime);
	}

	public inline function prepareFrame(painter:Painter):Void
	{
		if (painter == null) return;
		painter.setTelemetryDetailCapture(shouldCaptureTelemetryDetailFrame());
	}

	public inline function dispatchFrame(runtime:GraphaxeRuntime, context:RenderContext, stats:RenderStats, updateMetrics:UpdatePhaseMetrics,
			dispatchEventCallback:Dynamic->Void):Void
	{
		var activeRouter = router;
		var hasRouterSinks = activeRouter != null && activeRouter.hasSinks();
		var hasFrameListeners = runtime != null && runtime.hasEventListener(gx.events.RenderTelemetryEvent.FRAME);
		if (stats == null || (!hasRouterSinks && !hasFrameListeners) || runtime == null || context == null) return;

		renderTelemetryFrameIndex++;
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
		if (hasRouterSinks) activeRouter.emitFrame(event);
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
		gx.telemetry._internal.TelemetryBootstrap.releaseRuntime(runtime);
		if (router != null)
		{
			router.close();
			router = null;
		}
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

	public inline function prepareFrame(painter:Painter):Void {}

	public inline function dispatchFrame(runtime:GraphaxeRuntime, context:RenderContext, stats:RenderStats, updateMetrics:UpdatePhaseMetrics,
			dispatchEventCallback:Dynamic->Void):Void {}

	public inline function close(runtime:GraphaxeRuntime):Void {}
}
#end
