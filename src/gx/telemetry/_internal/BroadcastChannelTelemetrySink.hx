#if (telemetry && js)
package gx.telemetry._internal;

import gx.errors.StateError;
import js.Browser;
import js.html.BroadcastChannel;

/**
 * Publishes telemetry records over a browser `BroadcastChannel`.
 *
 * Records are sent as one NDJSON string per channel message so browser tooling can reuse the same
 * transport contract as file-backed profiler sessions.
 */
@:dox(hide)
class BroadcastChannelTelemetrySink implements TelemetrySink
{
	/** Broadcast channel name used for outgoing telemetry. */
	public var channelName(default, null):String;

	private var channel:BroadcastChannel;
	private var serializer:NdjsonTelemetrySink;

	/**
	 * Creates a broadcast-channel telemetry sink.
	 *
	 * @param channelName Channel name shared with the profiler UI.
	 * @throws StateError If `BroadcastChannel` is unavailable in the current browser.
	 */
	public function new(channelName:String = "gx.telemetry")
	{
		if (!isSupported())
		{
			throw new StateError("BroadcastChannel is not supported by this browser.");
		}

		this.channelName = channelName;
		channel = new BroadcastChannel(channelName);
		serializer = new NdjsonTelemetrySink(postChunk);
	}

	/** @return `true` when the current browser exposes `BroadcastChannel`. */
	public static function isSupported():Bool
	{
		return Browser.window != null && Reflect.field(Browser.window, "BroadcastChannel") != null;
	}

	public function accept(record:TelemetryRecord):Void
	{
		if (serializer != null) serializer.accept(record);
	}

	public function isActive():Bool
	{
		return serializer != null;
	}

	public function flush():Void {}

	public function close():Void
	{
		if (serializer != null)
		{
			serializer.close();
			serializer = null;
		}
		if (channel != null)
		{
			channel.close();
			channel = null;
		}
	}

	private inline function postChunk(chunk:String):Void
	{
		if (channel != null) channel.postMessage(chunk);
	}
}
#end
