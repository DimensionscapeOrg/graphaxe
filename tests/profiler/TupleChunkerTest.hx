package profiler;

import gx.telemetry._internal.link.TupleChunker;
import utest.Assert;
import utest.Test;

class TupleChunkerTest extends Test
{
	function testWholeArrayFitsInOneChunk():Void
	{
		var chunks = collect([1, 7, 3, 2, 8, 9, 4], 100, TupleChunker.sampleTupleLength);
		Assert.equals(1, chunks.length);
		Assert.same([1, 7, 3, 2, 8, 9, 4], chunks[0]);
	}

	function testSplitsOnTupleBoundary():Void
	{
		// Tuples of 3, 4 and 3 Ints; at most 7 per chunk.
		var chunks = collect([1, 7, 3, 2, 8, 9, 4, 1, 5, 6], 7, TupleChunker.sampleTupleLength);
		Assert.equals(2, chunks.length);
		Assert.same([1, 7, 3, 2, 8, 9, 4], chunks[0]);
		Assert.same([1, 5, 6], chunks[1]);
	}

	function testOversizedTupleIsSentAlone():Void
	{
		var chunks = collect([1, 1, 1, 4, 1, 2, 3, 4, 5, 1, 1, 1], 5, TupleChunker.sampleTupleLength);
		Assert.equals(3, chunks.length);
		Assert.same([4, 1, 2, 3, 4, 5], chunks[1]);
	}

	function testMalformedTailIsDroppedAndCounted():Void
	{
		var chunks:Array<Array<Int>> = [];
		var dropped = TupleChunker.forEachChunk([0, 1, 2, 9, 9, 7, 3], 100, TupleChunker.allocationTupleLength, chunk -> chunks.push(chunk));
		Assert.equals(1, chunks.length);
		Assert.same([0, 1, 2, 9, 9], chunks[0]);
		Assert.equals(2, dropped);
	}

	function testTupleRunningPastTheEndIsDropped():Void
	{
		var chunks:Array<Array<Int>> = [];
		var dropped = TupleChunker.forEachChunk([2, 1, 2, 3, 5, 1], 100, TupleChunker.sampleTupleLength, chunk -> chunks.push(chunk));
		Assert.same([[2, 1, 2, 3]], chunks);
		Assert.equals(2, dropped);
	}

	function testEmptyArraySendsNothing():Void
	{
		Assert.equals(0, collect([], 10, TupleChunker.sampleTupleLength).length);
	}

	static function collect(data:Array<Int>, maxInts:Int, length:(Array<Int>, Int) -> Int):Array<Array<Int>>
	{
		var chunks:Array<Array<Int>> = [];
		TupleChunker.forEachChunk(data, maxInts, length, chunk -> chunks.push(chunk));
		return chunks;
	}
}
