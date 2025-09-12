#if telemetry
package gx.telemetry;

/**
 * Public runtime-facing telemetry facade used to attach sinks and flush profiler output.
 *
 * Internal routing, session lifecycle, and frame emission stay behind the telemetry implementation.
 */
@:dox(hide)
interface RuntimeTelemetry
{
	function addNdjsonSink(writer:String->Void):RuntimeTelemetryBinding;
	#if js
	function addBroadcastChannelSink(channelName:String = "gx.telemetry"):RuntimeTelemetryBinding;
	#end
	#if sys
	function addNdjsonFileSink(path:String, append:Bool = false):RuntimeTelemetryBinding;
	#end
	function clearSinks():Void;
	function hasSinks():Bool;
	function flush():Void;
}
#end
