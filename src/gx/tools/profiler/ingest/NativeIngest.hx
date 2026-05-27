package gx.tools.profiler.ingest;

import haxe.Json;

/**
 * Decodes native (hxcpp) frames from the link into `cpu/samples`, `memory/gc` and `memory/allocations` records,
 * and keeps the tables a viewer joining mid-session needs (`runtime/tables`).
 *
 * Pure Haxe apart from writing through `TraceWriter`, so the decoding is unit-tested on the interpreter.
 */
@:dox(hide)
class NativeIngest
{
	public static inline final TICK_US:Int = 1000;

	public var names(default, null):NameTable;
	public var nodes(default, null):NodeTable;

	private var writer:TraceWriter;
	private var allocations:AllocationDecoder;
	private var weights:Map<Int, Int> = new Map();
	private var malformedSamples:Int = 0;
	private var zoneNames:Map<Int, String> = new Map();
	private var lastRuntimeId:String = null;
	private var lastTsUs:Float = 0.0;

	public function new(writer:TraceWriter)
	{
		this.writer = writer;
		reset();
	}

	/** Forgets everything: a new app process starts a new trace and a new viewer session. */
	public function reset():Void
	{
		names = new NameTable();
		nodes = new NodeTable();
		allocations = new AllocationDecoder(names, nodes);
		weights = new Map();
		malformedSamples = 0;
		zoneNames = new Map();
		lastRuntimeId = null;
	}

	/** Watches app records for zone names and the primary runtime id, for `runtime/tables`. */
	public function observeRecords(ndjson:String):Void
	{
		if (ndjson == null || ndjson.indexOf("\"stream\":\"zones\"") < 0) return;
		for (line in ndjson.split("\n"))
		{
			if (line.indexOf("\"stream\":\"zones\"") < 0) continue;
			var record:Dynamic = try Json.parse(line) catch (_:Dynamic) null;
			if (record == null) continue;
			lastRuntimeId = Std.string(Reflect.field(record, "runtimeId"));
			var payload:Dynamic = Reflect.field(record, "payload");
			var entries:Array<Dynamic> = payload != null ? Reflect.field(payload, "names") : null;
			if (entries == null) continue;
			for (entry in entries)
			{
				var pair:Array<Dynamic> = entry;
				if (pair != null && pair.length >= 2) zoneNames.set(Std.int(pair[0]), Std.string(pair[1]));
			}
		}
	}

	public function acceptNames(epoch:Int, firstNativeId:Int, nativeNames:Array<String>):Void
	{
		names.setNativeNames(epoch, firstNativeId, nativeNames);
	}

	public function acceptSamples(epoch:Int, samples:Array<Int>):Void
	{
		malformedSamples += SampleDecoder.decode(samples, names, nodes, weights);
	}

	public function acceptAllocStacks(epoch:Int, firstStackId:Int, stacks:Array<Int>):Void
	{
		allocations.acceptStacks(epoch, firstStackId, stacks);
	}

	public function acceptAllocations(epoch:Int, data:Array<Int>):Void
	{
		allocations.acceptAllocations(epoch, data);
	}

	/** Writes this native frame's records. Companion records use `seq = frame`, so viewer keys never collide. */
	public function endFrame(epoch:Int, runtimeId:String, frame:Int, tsUs:Float, threadId:Int, gcTimeUs:Int, gcOverheadUs:Int,
			truncatedInts:Int):Void
	{
		lastRuntimeId = runtimeId;
		lastTsUs = tsUs;
		var out = new StringBuf();
		var weightList:Array<Array<Int>> = [for (node in weights.keys()) [node, weights.get(node)]];
		if (weightList.length > 0)
		{
			addRecord(out, "cpu", "samples", runtimeId, frame, tsUs, {
				tickUs: TICK_US,
				threadId: threadId,
				names: names.takeNew(),
				nodes: nodes.takeNew(),
				weights: weightList,
				malformed: malformedSamples
			});
		}
		addRecord(out, "memory", "gc", runtimeId, frame, tsUs, {
			gcTimeUs: gcTimeUs,
			gcOverheadUs: gcOverheadUs
		});
		if (allocations.hasFrameData || truncatedInts > 0)
		{
			addRecord(out, "memory", "allocations", runtimeId, frame, tsUs, allocations.takeFramePayload(truncatedInts));
		}
		weights = new Map();
		malformedSamples = 0;
		if (writer != null) writer.append(out.toString());
	}

	/** @return One `runtime/tables` line with every name, node and zone name known so far, or "" when empty. */
	public function buildTablesRecord():String
	{
		if (lastRuntimeId == null || (names.count == 0 && nodes.count == 0 && !zoneNames.keys().hasNext())) return "";
		var zoneList:Array<Array<Dynamic>> = [for (id in zoneNames.keys()) ([id, zoneNames.get(id)] : Array<Dynamic>)];
		var out = new StringBuf();
		addRecord(out, "runtime", "tables", lastRuntimeId, null, lastTsUs, {
			zoneNames: zoneList,
			names: names.snapshot(),
			nodes: nodes.snapshot()
		}, 0);
		return out.toString();
	}

	private static function addRecord(out:StringBuf, stream:String, kind:String, runtimeId:String, frame:Null<Int>, tsUs:Float,
			payload:Dynamic, ?seq:Int):Void
	{
		out.add(Json.stringify({
			v: 1,
			stream: stream,
			kind: kind,
			tsUs: tsUs,
			runtimeId: runtimeId,
			seq: seq != null ? seq : (frame != null ? frame : 0),
			frame: frame,
			payload: payload
		}));
		out.add("\n");
	}
}
