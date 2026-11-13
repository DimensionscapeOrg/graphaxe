package gx.tools.profiler.ingest;

/**
 * Aggregates hxcpp allocation data per frame, by allocated type and allocating call stack.
 *
 * Stack definitions are `[count, nameId (innermost first) ...]`, numbered from 0 in each epoch. Allocation
 * tuples are `[0, objectId, typeNameId, sizeBytes, stackId]`; collections `[1, objectId]`; moves
 * `[2, oldObjectId, newObjectId, newSizeBytes]`.
 *
 * Byte totals are Floats started from float literals: the interpreter keeps an Int stored in a Float as a 32 bit
 * Int, which would overflow.
 */
@:dox(hide)
class AllocationDecoder
{
	// Every tracked object costs an object of its own, which the interpreter cannot afford at this scale.
	public static inline final MAX_LIVE_OBJECTS:Int = #if eval 500000 #else 4000000 #end;

	private var names:NameTable;
	private var nodes:NodeTable;
	private var stackNodes:Array<Int> = [];
	private var epoch:Int = -1;

	// Live objects: objectId -> [typeNameId, sizeBytes, nodeId]. Disabled (null) after MAX_LIVE_OBJECTS.
	private var live:Map<Int, Array<Int>> = new Map();
	private var liveObjects:Int = 0;
	private var liveBytes:Float = 0.0;

	// Per-frame aggregation, key "typeNameId:nodeId" -> [count, bytes].
	private var rows:Map<String, Array<Float>> = new Map();
	private var rowCount:Int = 0;
	// Signed changes to live objects by allocating stack, including collections and buffer resizes.
	private var liveRows:Map<String, Array<Float>> = new Map();
	private var freedCount:Int = 0;
	private var freedBytes:Float = 0.0;
	private var malformed:Int = 0;

	public function new(names:NameTable, nodes:NodeTable)
	{
		this.names = names;
		this.nodes = nodes;
	}

	public function reset():Void
	{
		stackNodes = [];
		epoch = -1;
		live = new Map();
		liveObjects = 0;
		liveBytes = 0.0;
		clearFrame();
	}

	public function acceptStacks(epoch:Int, firstStackId:Int, stacks:Array<Int>):Void
	{
		switchEpoch(epoch);
		var stackId = firstStackId;
		var index = 0;
		while (index < stacks.length)
		{
			var count = stacks[index];
			if (count < 0 || index + 1 + count > stacks.length)
			{
				malformed += stacks.length - index;
				return;
			}
			// Innermost first on the wire; walk it from the outermost frame.
			var node = 0;
			var offset = count;
			while (offset > 0)
			{
				node = nodes.child(node, names.viewerId(stacks[index + offset]));
				offset--;
			}
			while (stackNodes.length < stackId) stackNodes.push(0);
			if (stackId < stackNodes.length) stackNodes[stackId] = node else stackNodes.push(node);
			stackId++;
			index += count + 1;
		}
	}

	public function acceptAllocations(epoch:Int, data:Array<Int>):Void
	{
		switchEpoch(epoch);
		var index = 0;
		while (index < data.length)
		{
			switch (data[index])
			{
				case 0 if (index + 5 <= data.length):
					var objectId = data[index + 1];
					var typeNameId = names.viewerId(data[index + 2]);
					var size = data[index + 3];
					var stackId = data[index + 4];
					var node = stackId >= 0 && stackId < stackNodes.length ? stackNodes[stackId] : 0;
					addRow(typeNameId, node, size);
					trackLive(objectId, typeNameId, size, node);
					index += 5;
				case 1 if (index + 2 <= data.length):
					collect(data[index + 1]);
					index += 2;
				case 2 if (index + 4 <= data.length):
					move(data[index + 1], data[index + 2], data[index + 3]);
					index += 4;
				default:
					malformed += data.length - index;
					return;
			}
		}
	}

	public var hasFrameData(get, never):Bool;

	private function get_hasFrameData():Bool
	{
		return rowCount > 0 || freedCount > 0 || liveRows.keys().hasNext();
	}

	/** @return The `memory/allocations` payload for the frame, then starts a new frame. */
	public function takeFramePayload(truncatedInts:Int):Dynamic
	{
		// Truncation drops collections as well as allocations, so live totals stop adding up. Start them over:
		// from then on they count objects allocated since this frame, which stays correct.
		if (truncatedInts > 0 && live != null)
		{
			live = new Map();
			liveObjects = 0;
			liveBytes = 0.0;
		}
		var rowList:Array<Array<Dynamic>> = [];
		for (key in rows.keys())
		{
			var parts = key.split(":");
			var totals = rows.get(key);
			rowList.push([Std.parseInt(parts[0]), Std.parseInt(parts[1]), Std.int(totals[0]), totals[1]]);
		}
		var payload = {
			names: names.takeNew(),
			nodes: nodes.takeNew(),
			rows: rowList,
			liveDeltas: [for (key in liveRows.keys()) {
				var parts = key.split(":");
				var totals = liveRows.get(key);
				([Std.parseInt(parts[0]), Std.parseInt(parts[1]), Std.int(totals[0]), totals[1]] : Array<Dynamic>);
			}],
			freedCount: freedCount,
			freedBytes: freedBytes,
			liveCount: live != null ? liveObjects : -1,
			liveBytes: live != null ? liveBytes : -1.0,
			truncated: truncatedInts,
			malformed: malformed
		};
		clearFrame();
		return payload;
	}

	private function addRow(typeNameId:Int, node:Int, size:Int):Void
	{
		var key = typeNameId + ":" + node;
		var totals = rows.get(key);
		if (totals == null)
		{
			totals = [0.0, 0.0];
			rows.set(key, totals);
			rowCount++;
		}
		totals[0] += 1.0;
		totals[1] += size / 1;
	}

	private function addLiveRow(typeNameId:Int, node:Int, count:Int, bytes:Float):Void
	{
		var key = typeNameId + ":" + node;
		var totals = liveRows.get(key);
		if (totals == null)
		{
			totals = [0.0, 0.0];
			liveRows.set(key, totals);
		}
		totals[0] += count;
		totals[1] += bytes;
	}

	private function trackLive(objectId:Int, typeNameId:Int, size:Int, node:Int):Void
	{
		if (live == null) return;
		if (!live.exists(objectId))
		{
			if (liveObjects >= MAX_LIVE_OBJECTS)
			{
				live = null;
				return;
			}
			liveObjects++;
		}
		else
		{
			var previous = live.get(objectId);
			liveBytes -= previous[1] / 1;
			addLiveRow(previous[0], previous[2], -1, -previous[1] / 1);
		}
		live.set(objectId, [typeNameId, size, node]);
		liveBytes += size / 1;
		addLiveRow(typeNameId, node, 1, size / 1);
	}

	private function collect(objectId:Int):Void
	{
		if (live == null)
		{
			// Live tracking is off: the collection still counts, its size is unknown.
			freedCount++;
			return;
		}
		var entry = live.get(objectId);
		if (entry == null) return;
		live.remove(objectId);
		liveObjects--;
		liveBytes -= entry[1] / 1;
		addLiveRow(entry[0], entry[2], -1, -entry[1] / 1);
		freedCount++;
		freedBytes += entry[1] / 1;
	}

	private function move(oldId:Int, newId:Int, newSize:Int):Void
	{
		if (live == null) return;
		var entry = live.get(oldId);
		if (entry == null) return;
		live.remove(oldId);
		liveObjects--;
		liveBytes -= entry[1] / 1;
		addLiveRow(entry[0], entry[2], -1, -entry[1] / 1);
		trackLive(newId, entry[0], newSize, entry[2]);
	}

	private function switchEpoch(value:Int):Void
	{
		if (value == epoch) return;
		epoch = value;
		stackNodes = [];
	}

	private function clearFrame():Void
	{
		rows = new Map();
		liveRows = new Map();
		rowCount = 0;
		freedCount = 0;
		freedBytes = 0.0;
		malformed = 0;
	}
}
