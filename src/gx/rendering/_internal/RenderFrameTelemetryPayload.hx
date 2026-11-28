#if telemetry
package gx.rendering._internal;

import gx.events.RenderTelemetryEvent;
import gx.rendering.RenderPhaseMetrics;
import gx.runtime.UpdatePhaseMetrics;

/**
 * Typed frame payload exported through the profiler telemetry router.
 */
@:dox(hide)
class RenderFrameTelemetryPayload
{
	public var drawCalls(default, null):Int;
	public var quads(default, null):Int;
	public var textureUploads(default, null):Int;
	public var drawnObjects(default, null):Int;
	public var skippedObjects(default, null):Int;
	public var batchGroups(default, null):Array<RenderBatchGroupTelemetry>;
	public var rendererMetrics(default, null):RenderPhaseMetrics;
	public var updateMetrics(default, null):UpdatePhaseMetrics;

	public function new(drawCalls:Int, quads:Int, textureUploads:Int, batchGroups:Array<RenderBatchGroupTelemetry>, rendererMetrics:RenderPhaseMetrics,
			updateMetrics:UpdatePhaseMetrics, drawnObjects:Int = 0, skippedObjects:Int = 0)
	{
		this.drawCalls = drawCalls;
		this.drawnObjects = drawnObjects;
		this.skippedObjects = skippedObjects;
		this.quads = quads;
		this.textureUploads = textureUploads;
		this.batchGroups = RenderBatchGroupTelemetry.cloneArray(batchGroups);
		this.rendererMetrics = rendererMetrics;
		this.updateMetrics = updateMetrics;
	}

	public function toDynamic():Dynamic
	{
		var compressedBatchGroups = RenderBatchTelemetryCodec.encodeGroups(batchGroups);
		return {
			drawCalls: drawCalls,
			quads: quads,
			textureUploads: textureUploads,
			drawnObjects: drawnObjects,
			skippedObjects: skippedObjects,
			batchGroups: [],
			batchGroupsCompressed: compressedBatchGroups,
			rendererMetrics: toRenderPhaseMetricsDynamic(rendererMetrics),
			updateMetrics: toUpdatePhaseMetricsDynamic(updateMetrics)
		};
	}

	public static function fromEvent(event:RenderTelemetryEvent):RenderFrameTelemetryPayload
	{
		return new RenderFrameTelemetryPayload(event.drawCalls, event.quads, event.textureUploads, event.batchGroups, event.rendererMetrics, event.updateMetrics,
			event.drawnObjects, event.skippedObjects);
	}

	private static function toRenderPhaseMetricsDynamic(metrics:RenderPhaseMetrics):Dynamic
	{
		if (metrics == null) return {};
		var payload:Dynamic = {
			batchSubmitUs: metrics.batchSubmitUs,
			arrayTextureBatchDrawCalls: metrics.arrayTextureBatchDrawCalls,
			canonicalIndexBatches: metrics.canonicalIndexBatches,
			drawSubmitUs: metrics.drawSubmitUs,
			fastQuadDrawCalls: metrics.fastQuadDrawCalls,
			framebufferSwitchCount: metrics.framebufferSwitchCount,
			indexUploadBytes: metrics.indexUploadBytes,
			indexUploadUs: metrics.indexUploadUs,
			meshBatchDrawCalls: metrics.meshBatchDrawCalls,
			multiBatchPrioritySplitCount: metrics.multiBatchPrioritySplitCount,
			renderTargetClearCount: metrics.renderTargetClearCount,
			renderTargetTextureBindCount: metrics.renderTargetTextureBindCount,
			retainedReplayDrawCalls: metrics.retainedReplayDrawCalls,
			sceneBuildUs: metrics.sceneBuildUs,
			singleTextureBatchDrawCalls: metrics.singleTextureBatchDrawCalls,
			texturedQuadDrawCalls: metrics.texturedQuadDrawCalls,
			textureBindCount: metrics.textureBindCount,
			textureBindUs: metrics.textureBindUs,
			textureResolveUs: metrics.textureResolveUs,
			unsupportedDrawCalls: metrics.unsupportedDrawCalls,
			unsupportedDrawBatches: metrics.unsupportedDrawBatches,
			multiTextureBatchDrawCalls: metrics.multiTextureBatchDrawCalls,
			vertexUploadBytes: metrics.vertexUploadBytes,
			vertexUploadUs: metrics.vertexUploadUs
		};
		#if advanced_stats
		Reflect.setField(payload, "advancedBlendPassCount", metrics.advancedBlendPassCount);
		Reflect.setField(payload, "advancedBlendBackdropCopyCount", metrics.advancedBlendBackdropCopyCount);
		Reflect.setField(payload, "advancedBlendCompositeUs", metrics.advancedBlendCompositeUs);
		#end
		return payload;
	}

	private static function toUpdatePhaseMetricsDynamic(metrics:UpdatePhaseMetrics):Dynamic
	{
		if (metrics == null) return {};
		return {
			totalUs: metrics.totalUs,
			jugglerUs: metrics.jugglerUs,
			enterFrameUs: metrics.enterFrameUs,
			movieClipUs: metrics.movieClipUs,
			enterFrameListenerCount: metrics.enterFrameListenerCount,
			movieClipCount: metrics.movieClipCount,
			offscreenPassCount: metrics.offscreenPassCount,
			offscreenDrawCallCount: metrics.offscreenDrawCallCount
		};
	}
}
#end
