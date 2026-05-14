#if (telemetry && crossbyte)
package gx.telemetry._internal.link;

import gx.telemetry._internal.TelemetryRecord;
import gx.telemetry._internal.TelemetryRouter;
import gx.telemetry._internal.TelemetrySink;
import haxe.Json;

/**
 * Sends one router's records to the profiler companion over the link.
 *
 * Records are batched as NDJSON and sent once per frame (or sooner, when a batch reaches
 * `ProfilerWire.MAX_CALL_CHARS`). While the link is down nothing is queued: records are counted as dropped,
 * and the router replays its session bootstrap on the next connection.
 */
@:dox(hide)
class ProfilerLinkSink implements TelemetrySink
{
	private var link:ProfilerLink;
	private var router:TelemetryRouter;
	private var buffer:StringBuf = new StringBuf();
	private var bufferedChars:Int = 0;
	private var closed:Bool = false;

	public function new(link:ProfilerLink, router:TelemetryRouter)
	{
		this.link = link;
		this.router = router;
		link.addSink(this);
	}

	public function accept(record:TelemetryRecord):Void
	{
		if (closed || record == null) return;
		if (!link.isConnected())
		{
			link.droppedRecords++;
			return;
		}
		var line = Json.stringify(record.toDynamic());
		buffer.add(line);
		buffer.add("\n");
		bufferedChars += line.length + 1;
		if (bufferedChars >= ProfilerWire.MAX_CALL_CHARS) flush();
	}

	public function isActive():Bool
	{
		return !closed && link.isConnected();
	}

	public function flush():Void
	{
		if (bufferedChars == 0) return;
		var chunk = buffer.toString();
		buffer = new StringBuf();
		bufferedChars = 0;
		link.sendRecords(chunk);
	}

	/** Re-sends the router's session start and capabilities after a (re)connection. */
	public function replayBootstrap():Void
	{
		if (!closed && router != null) router.replayBootstrap(this);
	}

	public function close():Void
	{
		if (closed) return;
		flush();
		closed = true;
		link.removeSink(this);
		// Closing usually means the runtime is shutting down: push the session end out before the process exits.
		CrossbyteHost.drain();
	}
}
#end
