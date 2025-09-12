#if telemetry
package gx.telemetry;

/**
 * Opaque attachment handle returned by runtime telemetry setup methods.
 *
 * The underlying sink/router machinery stays internal; callers can only flush or close their own
 * attachment.
 */
@:dox(hide)
interface RuntimeTelemetryBinding
{
	/** Flushes any buffered output owned by this telemetry attachment. */
	function flush():Void;
	/** Closes and detaches the telemetry attachment. */
	function close():Void;
}
#end
