#if crossbyte
package gx.tools.profiler.ingest;

import crossbyte.rpc.RPCHandler;
import gx.telemetry._internal.link.ProfilerDownlinkCommands;
import gx.telemetry._internal.link.ProfilerUplinkContract;
import gx.telemetry._internal.link.ProfilerWire;

/** Answers one connected app's uplink calls. One handler per connection. */
@:dox(hide)
class ProfilerUplinkHandler extends RPCHandler implements ProfilerUplinkContract
{
	private var ingest:ProfilerIngest;
	private var downlink:ProfilerDownlinkCommands;
	private var transport:String;
	private var accepted:Bool = false;

	public function new(ingest:ProfilerIngest, downlink:ProfilerDownlinkCommands, transport:String)
	{
		this.ingest = ingest;
		this.downlink = downlink;
		this.transport = transport;
	}

	public function appHello(protocol:Int, processKey:String, appName:String, target:String, token:String):Void
	{
		if (protocol != ProfilerWire.PROTOCOL)
		{
			Sys.println("Graphaxe profiler: ignoring " + appName + ", it speaks profiler protocol " + protocol + " (expected "
				+ ProfilerWire.PROTOCOL + ").");
			return;
		}
		accepted = true;
		ingest.acceptHello(downlink, transport, processKey, appName + " (" + target + ")");
	}

	public function records(ndjson:String):Void
	{
		if (accepted) ingest.acceptRecords(ndjson);
	}

	public function nativeNames(epoch:Int, firstNativeId:Int, names:Array<String>):Void
	{
		if (accepted) ingest.native.acceptNames(epoch, firstNativeId, names);
	}

	public function nativeSamples(epoch:Int, samples:Array<Int>):Void
	{
		if (accepted) ingest.native.acceptSamples(epoch, samples);
	}

	public function nativeAllocStacks(epoch:Int, firstStackId:Int, stacks:Array<Int>):Void
	{
		if (accepted) ingest.native.acceptAllocStacks(epoch, firstStackId, stacks);
	}

	public function nativeAllocations(epoch:Int, data:Array<Int>):Void
	{
		if (accepted) ingest.native.acceptAllocations(epoch, data);
	}

	public function nativeFrameEnd(epoch:Int, runtimeId:String, frame:Int, tsUs:Float, threadId:Int, gcTimeUs:Int, gcOverheadUs:Int,
			truncatedInts:Int):Void
	{
		if (accepted) ingest.native.endFrame(epoch, runtimeId, frame, tsUs, threadId, gcTimeUs, gcOverheadUs, truncatedInts);
	}
}
#end
