package gx.rendering;

#if telemetry
import gx.rendering._internal.RenderBatchGroupTelemetry;
#end

/**
 * High-level frame statistics produced by the painter and render context.
 */
class RenderStats
{
	/** Total draw calls submitted during the frame. */
	public var drawCalls:Int = 0;
	/** Approximate quad count rendered during the frame. */
	public var quads:Int = 0;
	/** Display objects that were drawn, or looked through for others that were. */
	public var drawnObjects:Int = 0;
	/** Display objects left out, with all that was in them, for being off the screen or clipped away. */
	public var skippedObjects:Int = 0;
	/** Why each draw of the frame was a draw of its own, which is what to look at when there are more draw calls than there should be. */
	public final batchEnds = new BatchEnds();
	/** Lower-level renderer phase metrics for the frame. */
	public var rendererMetrics(default, null):RenderPhaseMetrics;
	/** Number of texture uploads performed during the frame. */
	public var textureUploads:Int = 0;
	#if telemetry
	/** Telemetry-only draw-call group snapshots captured for this frame. */
	public var batchGroups:Array<RenderBatchGroupTelemetry>;
	#end

	/** Creates an empty render-stats container. */
	public function new()
	{
		rendererMetrics = new RenderPhaseMetrics();
		#if telemetry
		batchGroups = [];
		#end
	}

	/** Resets all counters back to zero. */
	public function reset():Void
	{
		drawCalls = 0;
		quads = 0;
		drawnObjects = 0;
		skippedObjects = 0;
		batchEnds.reset();
		rendererMetrics.reset();
		textureUploads = 0;
		#if telemetry
		batchGroups.resize(0);
		#end
	}

	/** Adds counters from another render-stats snapshot. */
	public function addFrom(other:RenderStats):Void
	{
		drawCalls += other.drawCalls;
		quads += other.quads;
		drawnObjects += other.drawnObjects;
		skippedObjects += other.skippedObjects;
		batchEnds.addFrom(other.batchEnds);
		textureUploads += other.textureUploads;
		rendererMetrics.addFrom(other.rendererMetrics);
		#if telemetry
		if (other.batchGroups != null && other.batchGroups.length > 0) batchGroups = batchGroups.concat(RenderBatchGroupTelemetry.cloneArray(other.batchGroups));
		#end
	}
}
