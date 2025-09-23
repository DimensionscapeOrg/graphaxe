#if telemetry
package gx.telemetry._internal;

import gx.telemetry.RuntimeTelemetryBinding;

/**
 * Public attachment handle backed by one internal sink.
 */
@:dox(hide)
class TelemetryBindingHandle implements RuntimeTelemetryBinding
{
	private var closeCallback:Void->Void;
	private var flushCallback:Void->Void;
	private var closed:Bool = false;

	public function new(flushCallback:Void->Void, closeCallback:Void->Void)
	{
		this.flushCallback = flushCallback;
		this.closeCallback = closeCallback;
	}

	public function flush():Void
	{
		if (!closed && flushCallback != null) flushCallback();
	}

	public function close():Void
	{
		if (closed) return;
		closed = true;
		if (closeCallback != null) closeCallback();
		flushCallback = null;
		closeCallback = null;
	}
}
#end
