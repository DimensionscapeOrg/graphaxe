package gx.telemetry._internal.link;

/**
 * Splits a flat Int array of variable-length tuples into slices that never cut a tuple.
 *
 * Pure Haxe with no define guard, so the companion and the unit tests can use it.
 */
@:dox(hide)
class TupleChunker
{
	/** Hxcpp sample tuples: depth, depth name ids, ticks. */
	public static function sampleTupleLength(data:Array<Int>, index:Int):Int
	{
		var depth = data[index];
		return depth < 0 ? -1 : depth + 2;
	}

	/** Hxcpp allocation stack definitions: count, count name ids. */
	public static function stackTupleLength(data:Array<Int>, index:Int):Int
	{
		var count = data[index];
		return count < 0 ? -1 : count + 1;
	}

	/** Hxcpp allocation records: flag 0 allocation (5), flag 1 collection (2), flag 2 move (4). */
	public static function allocationTupleLength(data:Array<Int>, index:Int):Int
	{
		return switch (data[index])
		{
			case 0: 5;
			case 1: 2;
			case 2: 4;
			default: -1;
		};
	}

	/**
	 * Calls `send` with consecutive slices of `data`, each holding whole tuples and at most `maxInts` Ints.
	 * `tupleLength(data, index)` returns the length of the tuple that starts at `index`, or -1 when the data is
	 * malformed; the rest is then dropped. A tuple that runs past the end of `data` is dropped too. A single
	 * tuple longer than `maxInts` is sent alone.
	 *
	 * @return The number of Ints dropped as malformed.
	 */
	public static function forEachChunk(data:Array<Int>, maxInts:Int, tupleLength:(Array<Int>, Int) -> Int, send:Array<Int>->Void):Int
	{
		if (data == null || data.length == 0) return 0;
		var start = 0;
		var index = 0;
		while (index < data.length)
		{
			var length = tupleLength(data, index);
			if (length <= 0 || index + length > data.length)
			{
				if (index > start) send(data.slice(start, index));
				return data.length - index;
			}
			if (index > start && index + length - start > maxInts)
			{
				send(data.slice(start, index));
				start = index;
			}
			index += length;
		}
		if (index > start) send(data.slice(start, index));
		return 0;
	}
}
