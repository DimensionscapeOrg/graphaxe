#if telemetry
package gx.telemetry._internal;

import haxe.Json;

/**
 * Serializes telemetry records as newline-delimited JSON.
 *
 * The provided writer receives complete NDJSON chunks including the trailing newline.
 */
@:dox(hide)
class NdjsonTelemetrySink implements TelemetrySink
{
	private var closed:Bool = false;
	private var writer:String->Void;

	/**
	 * Creates an NDJSON telemetry sink.
	 *
	 * @param writer Callback that receives newline-terminated NDJSON chunks.
	 */
	public function new(writer:String->Void)
	{
		this.writer = writer;
	}

	public function accept(record:TelemetryRecord):Void
	{
		if (closed || writer == null || record == null) return;
		writer(Json.stringify(record.toDynamic()) + "\n");
	}

	public function isActive():Bool
	{
		return !closed && writer != null;
	}

	public function flush():Void {}

	public function close():Void
	{
		closed = true;
		writer = null;
	}
}
#end
