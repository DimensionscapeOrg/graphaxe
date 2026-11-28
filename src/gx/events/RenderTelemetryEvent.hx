#if telemetry
package gx.events;

import gx.gpu.GPUBackend;
import gx.rendering.GraphicsProfile;
import gx.rendering.RenderPhaseMetrics;
import gx.rendering.RenderStats;
import gx.rendering._internal.RenderBatchGroupTelemetry;
import gx.runtime.GraphaxeRuntime;
import gx.runtime.UpdatePhaseMetrics;

/**
 * Per-frame renderer telemetry event for external profiling integrations.
 *
 * This event is available only when compiled with `-D telemetry`.
 */
@:dox(hide)
class RenderTelemetryEvent extends Event
{
	/** Event type dispatched once after each successful runtime `render()` call. */
	public static inline var FRAME:EventType<RenderTelemetryEvent> = "renderTelemetryFrame";

	/** Runtime that emitted this telemetry snapshot. */
	public var runtime(default, null):GraphaxeRuntime;
	/** Monotonic render-frame index for this runtime. */
	public var frameIndex(default, null):Int;
	/** Timestamp captured when telemetry was emitted, in microseconds. */
	public var timestampUs(default, null):Float;

	/** Total draw calls submitted during the frame. */
	public var drawCalls(default, null):Int = 0;
	/** Approximate quad count rendered during the frame. */
	public var quads(default, null):Int = 0;
	/** Number of texture uploads performed during the frame. */
	public var textureUploads(default, null):Int = 0;
	/** Display objects drawn, or looked through for others that were. */
	public var drawnObjects(default, null):Int = 0;
	/** Display objects left out, with all that was in them, for being off the screen or clipped away. */
	public var skippedObjects(default, null):Int = 0;

	/** Copy of low-level renderer phase metrics for this frame. */
	public var rendererMetrics(default, null):RenderPhaseMetrics;
	/** Copy of the runtime update-phase metrics captured for this frame. */
	public var updateMetrics(default, null):UpdatePhaseMetrics;
	/** Telemetry-only draw-call group snapshots for this frame. */
	public var batchGroups(default, null):Array<RenderBatchGroupTelemetry>;

	/** Backend-detected graphics profile. */
	public var detectedGraphicsProfile(default, null):GraphicsProfile;
	/** Runtime-resolved graphics profile after policy and fallback. */
	public var resolvedGraphicsProfile(default, null):GraphicsProfile;
	/** Human-readable graphics profile summary from the render context. */
	public var graphicsProfileSummary(default, null):String;
	/** Active GPU backend identifier. */
	public var gpuBackend(default, null):GPUBackend;

	/** Maximum textures Graphaxe can bind in one batch this frame. */
	public var maxBatchTextureSlots(default, null):Int;
	/** Texture-slot cap imposed by the resolved graphics profile. */
	public var profileTextureSlotCap(default, null):Int;
	/** Raw fragment texture slots reported by the backend. */
	public var reportedTextureSlots(default, null):Int;

	/** Whether texture arrays are currently available. */
	public var supportsTextureArrays(default, null):Bool;
	/** Whether particle instancing is currently available. */
	public var supportsParticleInstancing(default, null):Bool;
	/** Detailed runtime reason for texture-array support or fallback. */
	public var textureArraySupportReason(default, null):String;

	/**
	 * Creates a frame telemetry event snapshot.
	 */
	public function new(runtime:GraphaxeRuntime, frameIndex:Int, timestampUs:Float, stats:RenderStats, updateMetrics:UpdatePhaseMetrics,
			detectedGraphicsProfile:GraphicsProfile, resolvedGraphicsProfile:GraphicsProfile, graphicsProfileSummary:String, gpuBackend:GPUBackend,
			maxBatchTextureSlots:Int, profileTextureSlotCap:Int, reportedTextureSlots:Int, supportsTextureArrays:Bool, supportsParticleInstancing:Bool,
			textureArraySupportReason:String, type:String = FRAME)
	{
		super(type);
		this.runtime = runtime;
		this.frameIndex = frameIndex;
		this.timestampUs = timestampUs;
		this.detectedGraphicsProfile = detectedGraphicsProfile;
		this.resolvedGraphicsProfile = resolvedGraphicsProfile;
		this.graphicsProfileSummary = graphicsProfileSummary;
		this.gpuBackend = gpuBackend;
		this.maxBatchTextureSlots = maxBatchTextureSlots;
		this.profileTextureSlotCap = profileTextureSlotCap;
		this.reportedTextureSlots = reportedTextureSlots;
		this.supportsTextureArrays = supportsTextureArrays;
		this.supportsParticleInstancing = supportsParticleInstancing;
		this.textureArraySupportReason = textureArraySupportReason;

		this.rendererMetrics = new RenderPhaseMetrics();
		this.updateMetrics = new UpdatePhaseMetrics();
		this.batchGroups = [];

		if (stats != null)
		{
			this.drawCalls = stats.drawCalls;
			this.quads = stats.quads;
			this.textureUploads = stats.textureUploads;
			this.drawnObjects = stats.drawnObjects;
			this.skippedObjects = stats.skippedObjects;
			if (stats.rendererMetrics != null) this.rendererMetrics.copyFrom(stats.rendererMetrics);
			if (stats.batchGroups != null) this.batchGroups = RenderBatchGroupTelemetry.cloneArray(stats.batchGroups);
		}

		if (updateMetrics != null)
		{
			this.updateMetrics.copyFrom(updateMetrics);
		}
	}
}
#end
