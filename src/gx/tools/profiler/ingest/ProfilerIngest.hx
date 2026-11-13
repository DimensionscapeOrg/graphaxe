#if crossbyte
package gx.tools.profiler.ingest;

import crossbyte.net.INetConnection;
import crossbyte.net.NetHost;
import crossbyte.rpc.RPCSession;
import gx.telemetry._internal.link.CrossbyteHost;
import gx.telemetry._internal.link.ProfilerDownlinkCommands;
import gx.telemetry._internal.link.ProfilerWire;

/**
 * Companion side of the profiler link: accepts app connections over TCP (native) and WebSocket (browser),
 * filters what they send, and appends it to the trace file the viewer tails.
 *
 * One app process at a time: a hello from a new process starts a new trace.
 */
@:dox(hide)
class ProfilerIngest
{
	public var tcpPort(default, null):Int = -1;
	public var wsPort(default, null):Int = -1;

	public var detailEveryFrame(default, null):Bool = false;
	public var cpuSampling(default, null):Bool = true;
	public var allocationTracking(default, null):Bool = false;

	public var writer(default, null):TraceWriter;
	public var native(default, null):NativeIngest;

	private var filter:RecordFilter = new RecordFilter();
	private var currentProcessKey:String = null;
	private var downlinks:Array<ProfilerDownlinkCommands> = [];
	private var hosts:Array<NetHost> = [];

	public function new(writer:TraceWriter, preferredTcpPort:Int, preferredWsPort:Int)
	{
		this.writer = writer;
		native = new NativeIngest(writer);
		CrossbyteHost.ensure();
		var tcpCandidates = [preferredTcpPort];
		for (offset in 2...5) tcpCandidates.push(preferredTcpPort + offset);
		for (port in tcpCandidates)
		{
			if (listen("tcp", port))
			{
				tcpPort = port;
				break;
			}
		}
		if (listen("ws", preferredWsPort)) wsPort = preferredWsPort;
		if (tcpPort < 0) Sys.println("Graphaxe profiler warning: no TCP port near " + preferredTcpPort + " was free; native apps cannot connect.");
		if (wsPort < 0) Sys.println("Graphaxe profiler warning: port " + preferredWsPort + " is busy; html5 apps need ?gxProfilerUri=ws://127.0.0.1:<port>/profiler.");
	}

	/** Runs Crossbyte's sockets. Call often (the companion calls it every 10 ms). */
	public function pump():Void
	{
		CrossbyteHost.advance();
	}

	public var connectedApps(get, never):Int;

	private function get_connectedApps():Int
	{
		return downlinks.length;
	}

	public function acceptHello(downlink:ProfilerDownlinkCommands, transport:String, processKey:String, appName:String):Void
	{
		if (processKey != currentProcessKey)
		{
			currentProcessKey = processKey;
			writer.reset();
			filter.reset();
			native.reset();
		}
		Sys.println("Graphaxe profiler runtime connected over " + transport + ": " + appName);
		downlink.setCaptureOptions(detailEveryFrame, cpuSampling, allocationTracking);
	}

	public function acceptRecords(ndjson:String):Void
	{
		var kept = filter.filter(ndjson);
		native.observeRecords(kept);
		writer.append(kept);
	}

	/**
	 * Allocation streams are too heavy for a companion running on the Haxe interpreter: it falls behind, stops
	 * answering the viewer, and the app's link backs up until it disconnects. Only a compiled companion takes them.
	 */
	public static inline final ALLOCATION_TRACKING_AVAILABLE:Bool = #if eval false #else true #end;

	public function setCaptureOptions(detail:Bool, cpu:Bool, alloc:Bool):Void
	{
		if (!ALLOCATION_TRACKING_AVAILABLE) alloc = false;
		detailEveryFrame = detail;
		cpuSampling = cpu;
		allocationTracking = alloc;
		for (downlink in downlinks) downlink.setCaptureOptions(detail, cpu, alloc);
	}

	/** Extra NDJSON for a viewer that joins mid-session: the name and node tables it missed. */
	public function buildTablesBootstrap():String
	{
		return native.buildTablesRecord();
	}

	private function listen(scheme:String, port:Int):Bool
	{
		var transport = scheme;
		try
		{
			var host = new NetHost(scheme + "://127.0.0.1:" + port, function(connection:INetConnection):Void
			{
				var downlink = new ProfilerDownlinkCommands();
				new RPCSession(connection, downlink, new ProfilerUplinkHandler(this, downlink, transport));
				downlinks.push(downlink);
				connection.onError = function(reason):Void
				{
					Sys.println("Graphaxe profiler runtime link error (" + transport + "): " + Std.string(reason));
				};
				connection.onClose = function(reason):Void
				{
					downlinks.remove(downlink);
					Sys.println("Graphaxe profiler runtime disconnected (" + transport + "): " + Std.string(reason));
				};
			});
			host.listen();
			hosts.push(host);
			return true;
		}
		catch (_:Dynamic)
		{
			return false;
		}
	}
}
#end
