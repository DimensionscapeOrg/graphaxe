#if telemetry
package gx.telemetry._internal;

/**
 * Internal consumer for profiler telemetry records.
 */
@:dox(hide)
interface TelemetrySink
{
	function accept(record:TelemetryRecord):Void;
	/** False when the sink cannot take records right now (failed, closed, or not connected). */
	function isActive():Bool;
	function flush():Void;
	function close():Void;
}
#end
