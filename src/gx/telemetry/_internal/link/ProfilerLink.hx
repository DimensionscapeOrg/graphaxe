#if (telemetry && crossbyte)
package gx.telemetry._internal.link;

import crossbyte.rpc.RPCSession;
import gx.telemetry._internal.ZoneRecorder;

/**
 * The app's one connection to the profiler companion.
 *
 * Created when the first runtime builds its router, but it creates no Crossbyte objects until the first frame
 * calls `pump()`: the app may still create its own Crossbyte application in between. The session redials by
 * itself, so a companion can start, stop and restart while the app runs.
 */
@:dox(hide)
class ProfilerLink
{
	public static var instance(get, null):ProfilerLink;

	public var uri(default, null):String;
	public var transport(default, null):String;
	public var processKey(default, null):String;

	/** Capture options set by the companion. Defaults match the companion's. */
	public var detailEveryFrame:Bool = false;
	public var cpuSampling:Bool = true;
	public var allocationTracking:Bool = false;

	public var droppedRecords:Int = 0;
	public var sentChars:Float = 0.0;
	public var reconnects:Int = 0;

	private var session:RPCSession<ProfilerUplinkCommands, Dynamic>;
	private var commands:ProfilerUplinkCommands;
	private var sinks:Array<ProfilerLinkSink> = [];
	private var started:Bool = false;
	private var wasConnected:Bool = false;
	private var everConnected:Bool = false;
	private var connectedHooks:Array<Void->Void> = [];

	private function new()
	{
		uri = resolveUri();
		transport = StringTools.startsWith(uri, "ws") ? "ws" : "tcp";
		processKey = Std.string(Date.now().getTime()) + "-" + Std.random(0x7fffffff);
	}

	private static function get_instance():ProfilerLink
	{
		if (instance == null) instance = new ProfilerLink();
		return instance;
	}

	/** Called once per render by every runtime. Connects, reads the downlink, and sends pending output. */
	public function pump():Void
	{
		start();
		CrossbyteHost.advance();
		var connected = isConnected();
		if (connected && !wasConnected) onConnected();
		if (!connected && wasConnected) haxe.Log.trace("Graphaxe profiler link disconnected from " + uri, null);
		wasConnected = connected;
	}

	public inline function isConnected():Bool
	{
		return session != null && session.connection != null && session.connection.connected;
	}

	/** Runs `hook` after every (re)connection, once the hello and bootstrap replays have been sent. */
	public function onEveryConnect(hook:Void->Void):Void
	{
		if (hook != null) connectedHooks.push(hook);
	}

	public function addSink(sink:ProfilerLinkSink):Void
	{
		if (sinks.indexOf(sink) < 0) sinks.push(sink);
	}

	public function removeSink(sink:ProfilerLinkSink):Void
	{
		sinks.remove(sink);
	}

	public function sendRecords(chunk:String):Void
	{
		if (!isConnected() || chunk == null || chunk.length == 0) return;
		commands.records(chunk);
		sentChars += chunk.length;
	}

	/** Uplink stubs for the native sampler. Valid only while connected. */
	public inline function uplink():ProfilerUplinkCommands
	{
		return commands;
	}

	/** Sends everything the sinks buffered during this frame. */
	public function flushFrame():Void
	{
		for (sink in sinks) sink.flush();
	}

	public function statsPayload():Dynamic
	{
		return {
			transport: transport,
			droppedRecords: droppedRecords,
			sentChars: sentChars,
			reconnects: reconnects
		};
	}

	public function setCaptureOptions(detailEveryFrame:Bool, cpuSampling:Bool, allocationTracking:Bool):Void
	{
		this.detailEveryFrame = detailEveryFrame;
		this.cpuSampling = cpuSampling;
		this.allocationTracking = allocationTracking;
	}

	private function start():Void
	{
		if (started) return;
		started = true;
		CrossbyteHost.ensure();
		commands = new ProfilerUplinkCommands();
		session = RPCSession.dial(uri, commands, new ProfilerDownlinkHandler(this));
		session.start();
	}

	private function onConnected():Void
	{
		commands.appHello(ProfilerWire.PROTOCOL, processKey, appName(), targetName(), "");
		for (sink in sinks) sink.replayBootstrap();
		ZoneRecorder.resendNames();
		for (hook in connectedHooks) hook();
		if (everConnected) reconnects++;
		everConnected = true;
		haxe.Log.trace("Graphaxe profiler link connected to " + uri, null);
	}

	private static function resolveUri():String
	{
		#if js
		var configured = readBrowserSetting("__gxProfilerUri", "gxProfilerUri", "gx.profiler.uri");
		if (configured != null) return configured;
		return "ws://127.0.0.1:" + ProfilerWire.DEFAULT_WS_PORT + ProfilerWire.DEFAULT_WS_PATH;
		#elseif sys
		var configured = Sys.getEnv("GRAPHAXE_PROFILER_URI");
		if (configured != null && StringTools.trim(configured).length > 0) return StringTools.trim(configured);
		return "tcp://127.0.0.1:" + ProfilerWire.DEFAULT_TCP_PORT;
		#else
		return "tcp://127.0.0.1:" + ProfilerWire.DEFAULT_TCP_PORT;
		#end
	}

	private static function appName():String
	{
		#if js
		return js.Browser.supported && js.Browser.document != null ? js.Browser.document.title : "browser";
		#elseif sys
		return haxe.io.Path.withoutDirectory(Sys.programPath());
		#else
		return "app";
		#end
	}

	private static function targetName():String
	{
		#if cpp
		return "cpp";
		#elseif hl
		return "hl";
		#elseif js
		return "html5";
		#else
		return "unknown";
		#end
	}

	#if js
	/** First non-empty value of a window global, a query parameter, then localStorage. */
	private static function readBrowserSetting(globalName:String, queryName:String, storageKey:String):String
	{
		if (!js.Browser.supported) return null;
		var fromGlobal:Dynamic = Reflect.field(js.Browser.window, globalName);
		if (fromGlobal != null && StringTools.trim(Std.string(fromGlobal)).length > 0) return StringTools.trim(Std.string(fromGlobal));
		try
		{
			var params = new js.html.URLSearchParams(js.Browser.location.search);
			var fromQuery = params.get(queryName);
			if (fromQuery != null && StringTools.trim(fromQuery).length > 0) return StringTools.trim(fromQuery);
		}
		catch (_:Dynamic) {}
		try
		{
			var fromStorage = js.Browser.window.localStorage != null ? js.Browser.window.localStorage.getItem(storageKey) : null;
			if (fromStorage != null && StringTools.trim(fromStorage).length > 0) return StringTools.trim(fromStorage);
		}
		catch (_:Dynamic) {}
		return null;
	}
	#end
}
#end
