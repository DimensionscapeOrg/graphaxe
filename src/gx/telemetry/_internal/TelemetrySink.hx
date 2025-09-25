#if telemetry
package gx.telemetry._internal;

/**
 * Internal consumer for profiler telemetry records.
 */
@:dox(hide)
interface TelemetrySink
{
	function accept(record:TelemetryRecord):Void;
	function flush():Void;
	function close():Void;
}
#end
