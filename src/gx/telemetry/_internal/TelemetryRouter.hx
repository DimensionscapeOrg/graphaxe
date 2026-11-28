#if telemetry
package gx.telemetry._internal;

import gx.events.RenderTelemetryEvent;
import gx.rendering._internal.RenderFrameTelemetryPayload;
import gx.runtime.GraphaxeRuntime;
import gx.utils.TimeTools;
import gx.telemetry.RuntimeTelemetry;
import gx.telemetry.RuntimeTelemetryBinding;

/**
 * Routes typed runtime telemetry into stable envelope records for external tooling.
 */
@:dox(hide)
class TelemetryRouter implements RuntimeTelemetry
{
	private static var nextRuntimeOrdinal:Int = 1;

	/** Runtime that owns this telemetry router. */
	public var runtime(default, null):GraphaxeRuntime;
	/** Stable runtime session id used in exported records. */
	public var runtimeId(default, null):String;

	private var sequence:Int = 0;
	private var sessionStarted:Bool = false;
	private var sessionStartTsUs:Float = 0.0;
	private var sessionStartedAtMs:Float = 0.0;
	private var sinks:Array<TelemetrySink> = [];

	/**
	 * Creates a telemetry router for one runtime.
	 */
	public function new(runtime:GraphaxeRuntime)
	{
		this.runtime = runtime;
		this.runtimeId = "runtime-" + nextRuntimeOrdinal++;
	}

	private function addSinkInternal(sink:TelemetrySink):RuntimeTelemetryBinding
	{
		if (sink == null) return null;
		if (sinks.indexOf(sink) < 0) sinks.push(sink);
		if (sessionStarted)
		{
			emitSessionStartToSink(sink, sessionStartTsUs);
			emitCapabilitiesToSink(sink, sessionStartTsUs);
		}
		return new TelemetryBindingHandle(
			function() {
				if (sink != null) sink.flush();
			},
			function() {
				removeSinkInternal(sink);
			}
		);
	}

	/**
	 * Creates and registers an NDJSON sink backed by a writer callback.
	 *
	 * @param writer Callback that receives newline-terminated NDJSON records.
	 * @return The created sink.
	 */
	public function addNdjsonSink(writer:String->Void):RuntimeTelemetryBinding
	{
		var sink = new NdjsonTelemetrySink(writer);
		return addSinkInternal(sink);
	}

	#if js
	/**
	 * Creates and registers a browser `BroadcastChannel` sink.
	 *
	 * @param channelName Shared channel name used by the profiler UI.
	 * @return The created sink.
	 */
	public function addBroadcastChannelSink(channelName:String = "gx.telemetry"):RuntimeTelemetryBinding
	{
		var sink = new BroadcastChannelTelemetrySink(channelName);
		return addSinkInternal(sink);
	}
	#end

	#if sys
	/**
	 * Creates and registers an NDJSON file sink.
	 *
	 * @param path Destination file path.
	 * @param append If `true`, appends to the destination file.
	 * @return The created sink.
	 */
	public function addNdjsonFileSink(path:String, append:Bool = false):RuntimeTelemetryBinding
	{
		var sink = new FileNdjsonTelemetrySink(path, append);
		return addSinkInternal(sink);
	}
	#end

	/** Removes and closes all sinks. */
	public function clearSinks():Void
	{
		for (sink in sinks)
		{
			if (sink != null) sink.close();
		}
		sinks.resize(0);
	}

	/** @return `true` when at least one attached sink can take records right now. */
	public function hasSinks():Bool
	{
		for (sink in sinks)
		{
			if (sink != null && sink.isActive()) return true;
		}
		return false;
	}

	/**
	 * Emits a typed render-frame event through the generic telemetry pipeline.
	 *
	 * @param gpuTimes The frames the graphics card has answered for since the last one, each with its microseconds.
	 */
	public function emitFrame(event:RenderTelemetryEvent, ?gpuTimes:Array<Array<Int>>):Void
	{
		if (event == null || sinks.length == 0) return;
		ensureSessionStarted(event.timestampUs);
		var payload:Dynamic = RenderFrameTelemetryPayload.fromEvent(event).toDynamic();
		var heap = HeapStats.sample(event.runtime);
		if (heap != null) Reflect.setField(payload, "heap", heap);
		if (gpuTimes != null && gpuTimes.length > 0) Reflect.setField(payload, "gpuTimes", gpuTimes);
		emit("render", "frame", event.timestampUs, payload, event.frameIndex);
		if (MemoryReport.isDue(event.frameIndex)) emit("memory", "report", event.timestampUs, MemoryReport.build(event.runtime), event.frameIndex);
	}

	/** Emits the zones recorded since the last call. Only the primary runtime's router emits them. */
	public function emitZones(frameIndex:Int):Void
	{
		if (!hasSinks() || !PrimaryRuntime.claim(this)) return;
		emit("zones", "frame", TimeTools.nowMicroseconds(), ZoneRecorder.takeFramePayload(), frameIndex);
	}

	/** Emits a generic telemetry record. */
	public function emit(stream:String, kind:String, tsUs:Float, payload:Dynamic, ?frame:Int):Void
	{
		if (sinks.length == 0) return;
		var record = new TelemetryRecord(stream, kind, tsUs, runtimeId, ++sequence, payload, frame);
		for (sink in sinks)
		{
			if (sink != null && sink.isActive()) sink.accept(record);
		}
	}

	/** Flushes all sinks. */
	public function flush():Void
	{
		for (sink in sinks)
		{
			if (sink != null) sink.flush();
		}
	}

	/** Emits a session-end record and closes all sinks. */
	public function close():Void
	{
		if (sessionStarted && sinks.length > 0)
		{
			emit("runtime", "session_end", TimeTools.nowMicroseconds(), {
				frameIndex: runtime != null ? runtime.getRenderTelemetryFrameIndex() : 0,
				endedAtMs: Date.now().getTime()
			});
		}
		clearSinks();
		PrimaryRuntime.release(this);
	}

	private inline function ensureSessionStarted(tsUs:Float):Void
	{
		if (sessionStarted) return;
		sessionStarted = true;
		sessionStartTsUs = tsUs;
		sessionStartedAtMs = Date.now().getTime();
		emit("runtime", "session_start", tsUs, {
			runtimeId: runtimeId,
			startedAtMs: sessionStartedAtMs
		});
		emit("runtime", "capabilities", tsUs, buildCapabilitiesPayload());
	}

	/**
	 * Re-sends this session's start and capabilities to one sink (a link that just reconnected). The replay
	 * carries the original `startedAtMs`, which is how the companion recognizes a session it already has.
	 */
	public function replayBootstrap(sink:TelemetrySink):Void
	{
		if (!sessionStarted || sink == null) return;
		emitSessionStartToSink(sink, sessionStartTsUs);
		emitCapabilitiesToSink(sink, sessionStartTsUs);
	}

	#if crossbyte
	/** Attaches this router to the process's profiler link. */
	public function addLinkSink():RuntimeTelemetryBinding
	{
		return addSinkInternal(new gx.telemetry._internal.link.ProfilerLinkSink(gx.telemetry._internal.link.ProfilerLink.instance, this));
	}
	#end

	private inline function emitSessionStartToSink(sink:TelemetrySink, tsUs:Float):Void
	{
		if (sink == null) return;
		if (sessionStartedAtMs <= 0.0) sessionStartedAtMs = Date.now().getTime();
		sink.accept(new TelemetryRecord("runtime", "session_start", tsUs, runtimeId, ++sequence, {
			runtimeId: runtimeId,
			startedAtMs: sessionStartedAtMs
		}));
	}

	private inline function emitCapabilitiesToSink(sink:TelemetrySink, tsUs:Float):Void
	{
		if (sink == null) return;
		sink.accept(new TelemetryRecord("runtime", "capabilities", tsUs, runtimeId, ++sequence, buildCapabilitiesPayload()));
	}

	private function buildCapabilitiesPayload():Dynamic
	{
		if (runtime == null)
		{
			return {
				graphicsProfileSummary: "runtime unavailable"
			};
		}

		return {
			detectedGraphicsProfile: Std.string(runtime.getDetectedGraphicsProfile()),
			resolvedGraphicsProfile: Std.string(runtime.getResolvedGraphicsProfile()),
			graphicsProfileSummary: runtime.getGraphicsProfileSummary(),
			gpuBackend: Std.string(runtime.getGPUBackend()),
			maxBatchTextureSlots: runtime.getMaxBatchTextureSlots(),
			profileTextureSlotCap: runtime.getProfileTextureSlotCap(),
			reportedTextureSlots: runtime.getReportedTextureSlots(),
			supportsTextureArrays: runtime.supportsTextureArrays(),
			supportsParticleInstancing: runtime.supportsParticleInstancing(),
			textureArraySupportReason: runtime.getTextureArraySupportReason()
		};
	}

	private function removeSinkInternal(sink:TelemetrySink):Void
	{
		if (sink == null) return;
		if (sinks.remove(sink)) sink.close();
	}
}
#end
