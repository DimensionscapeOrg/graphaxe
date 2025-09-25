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
			emitSessionStartToSink(sink, TimeTools.nowMicroseconds());
			emitCapabilitiesToSink(sink, TimeTools.nowMicroseconds());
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

	/** @return `true` when at least one sink is attached. */
	public inline function hasSinks():Bool
	{
		return sinks.length > 0;
	}

	/** Emits a typed render-frame event through the generic telemetry pipeline. */
	public function emitFrame(event:RenderTelemetryEvent):Void
	{
		if (event == null || sinks.length == 0) return;
		ensureSessionStarted(event.timestampUs);
		emit("render", "frame", event.timestampUs, RenderFrameTelemetryPayload.fromEvent(event).toDynamic(), event.frameIndex);
	}

	/** Emits a generic telemetry record. */
	public function emit(stream:String, kind:String, tsUs:Float, payload:Dynamic, ?frame:Int):Void
	{
		if (sinks.length == 0) return;
		var record = new TelemetryRecord(stream, kind, tsUs, runtimeId, ++sequence, payload, frame);
		for (sink in sinks)
		{
			if (sink != null) sink.accept(record);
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
	}

	private inline function ensureSessionStarted(tsUs:Float):Void
	{
		if (sessionStarted) return;
		sessionStarted = true;
		emit("runtime", "session_start", tsUs, {
			runtimeId: runtimeId,
			startedAtMs: Date.now().getTime()
		});
		emit("runtime", "capabilities", tsUs, buildCapabilitiesPayload());
	}

	private inline function emitSessionStartToSink(sink:TelemetrySink, tsUs:Float):Void
	{
		if (sink == null) return;
		sink.accept(new TelemetryRecord("runtime", "session_start", tsUs, runtimeId, ++sequence, {
			runtimeId: runtimeId,
			startedAtMs: Date.now().getTime()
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
