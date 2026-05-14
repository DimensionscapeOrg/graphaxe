#if crossbyte
package gx.telemetry._internal.link;

/**
 * Calls the profiled app makes on the profiler companion. Every call is one-way.
 *
 * Shared by the app and the companion, so it is guarded by `crossbyte` only (the companion does not define
 * `telemetry`).
 */
interface ProfilerUplinkContract
{
	/** First call on every new connection. `token` is reserved and sent empty. */
	function appHello(protocol:Int, processKey:String, appName:String, target:String, token:String):Void;
	/** One or more NDJSON records, each ending with "\n". */
	function records(ndjson:String):Void;
	/** hxcpp function and type names, 1-based native ids, starting at `firstNativeId`. */
	function nativeNames(epoch:Int, firstNativeId:Int, names:Array<String>):Void;
	/** Whole sample tuples of the current native frame: [depth, nameId (root first) ..., ticks] repeated. */
	function nativeSamples(epoch:Int, samples:Array<Int>):Void;
	/** Allocation stack definitions starting at `firstStackId`: [count, nameId (leaf first) ...] repeated. */
	function nativeAllocStacks(epoch:Int, firstStackId:Int, stacks:Array<Int>):Void;
	/** Whole allocation tuples of the current native frame. */
	function nativeAllocations(epoch:Int, data:Array<Int>):Void;
	/** Ends the current native frame. The companion emits its records for this frame now. */
	function nativeFrameEnd(epoch:Int, runtimeId:String, frame:Int, tsUs:Float, threadId:Int, gcTimeUs:Int, gcOverheadUs:Int,
		truncatedInts:Int):Void;
}
#end
