package profiler;

import gx.tools.profiler.ingest.AllocationDecoder;
import gx.tools.profiler.ingest.NameTable;
import gx.tools.profiler.ingest.NodeTable;
import gx.tools.profiler.ingest.SampleDecoder;
import utest.Assert;
import utest.Test;

class NativeDecodingTest extends Test
{
	function testNameTableInternsAndMapsNativeIds():Void
	{
		var names = new NameTable();
		names.setNativeNames(1, 1, ["Main.main", "Game.update"]);
		var update = names.viewerId(2);
		Assert.equals("Game.update", names.nameOf(update));
		Assert.equals(0, names.viewerId(3));
		Assert.equals(0, names.viewerId(0));
	}

	function testNewEpochKeepsViewerIds():Void
	{
		var names = new NameTable();
		names.setNativeNames(1, 1, ["Main.main", "Game.update"]);
		var update = names.viewerId(2);
		names.setNativeNames(2, 1, ["Game.update"]);
		Assert.equals(update, names.viewerId(1));
		Assert.equals(0, names.viewerId(2));
	}

	function testNamesGapIsPadded():Void
	{
		var names = new NameTable();
		names.setNativeNames(1, 3, ["Late.name"]);
		Assert.equals(0, names.viewerId(1));
		Assert.equals("Late.name", names.nameOf(names.viewerId(3)));
	}

	function testTakeNewReturnsEachNameOnce():Void
	{
		var names = new NameTable();
		names.intern("a");
		Assert.equals(1, names.takeNew().length);
		Assert.equals(0, names.takeNew().length);
		names.intern("b");
		Assert.same([[2, "b"]], names.takeNew());
		Assert.equals(2, names.snapshot().length);
	}

	function testNodeTableReusesPaths():Void
	{
		var nodes = new NodeTable();
		var a = nodes.child(0, 1);
		var b = nodes.child(a, 2);
		Assert.equals(b, nodes.child(a, 2));
		Assert.notEquals(b, nodes.child(a, 3));
		Assert.equals(a, nodes.parentOf(b));
		Assert.equals(3, nodes.takeNew().length);
		Assert.equals(0, nodes.takeNew().length);
	}

	function testSamplesAddTicksToLeaf():Void
	{
		var names = new NameTable();
		var nodes = new NodeTable();
		names.setNativeNames(1, 1, ["Main.main", "Game.update", "Game.draw"]);
		var weights = new Map<Int, Int>();
		var malformed = SampleDecoder.decode([2, 1, 2, 3, 2, 1, 2, 1, 2, 1, 3, 5], names, nodes, weights);
		Assert.equals(0, malformed);
		var main = nodes.child(0, names.viewerId(1));
		var update = nodes.child(main, names.viewerId(2));
		var draw = nodes.child(main, names.viewerId(3));
		Assert.equals(4, weights.get(update));
		Assert.equals(5, weights.get(draw));
		Assert.isNull(weights.get(main));
	}

	function testEmptyStackGoesOutsideHaxe():Void
	{
		var names = new NameTable();
		var nodes = new NodeTable();
		var weights = new Map<Int, Int>();
		SampleDecoder.decode([0, 7], names, nodes, weights);
		var outside = nodes.child(0, names.intern(SampleDecoder.OUTSIDE_HAXE));
		Assert.equals(7, weights.get(outside));
	}

	function testMalformedSamplesStop():Void
	{
		var names = new NameTable();
		var nodes = new NodeTable();
		var weights = new Map<Int, Int>();
		Assert.equals(3, SampleDecoder.decode([0, 1, 5, 1, 2], names, nodes, weights));
		Assert.equals(1, weights.get(nodes.child(0, names.intern(SampleDecoder.OUTSIDE_HAXE))));
	}

	function testAllocationsAggregateByTypeAndStack():Void
	{
		var names = new NameTable();
		var nodes = new NodeTable();
		names.setNativeNames(1, 1, ["Main.main", "Game.spawn", "Bullet"]);
		var decoder = new AllocationDecoder(names, nodes);
		// Stack 0, innermost first: Game.spawn, Main.main.
		decoder.acceptStacks(1, 0, [2, 2, 1]);
		decoder.acceptAllocations(1, [0, 100, 3, 32, 0, 0, 101, 3, 32, 0]);
		var payload:Dynamic = decoder.takeFramePayload(0);
		var rows:Array<Array<Dynamic>> = payload.rows;
		Assert.equals(1, rows.length);
		var spawnNode = nodes.child(nodes.child(0, names.viewerId(1)), names.viewerId(2));
		Assert.equals(names.viewerId(3), rows[0][0]);
		Assert.equals(spawnNode, rows[0][1]);
		Assert.equals(2, rows[0][2]);
		Assert.floatEquals(64.0, rows[0][3]);
		Assert.equals(2, payload.liveCount);
		Assert.floatEquals(64.0, payload.liveBytes);
	}

	function testCollectAndMoveUpdateLiveTotals():Void
	{
		var names = new NameTable();
		var nodes = new NodeTable();
		names.setNativeNames(1, 1, ["T"]);
		var decoder = new AllocationDecoder(names, nodes);
		decoder.acceptAllocations(1, [0, 1, 1, 10, -1, 0, 2, 1, 20, -1]);
		decoder.takeFramePayload(0);
		decoder.acceptAllocations(1, [1, 1, 2, 2, 3, 50, 1, 999]);
		var payload:Dynamic = decoder.takeFramePayload(0);
		Assert.equals(1, payload.freedCount);
		Assert.floatEquals(10.0, payload.freedBytes);
		Assert.equals(1, payload.liveCount);
		Assert.floatEquals(50.0, payload.liveBytes);
	}

	function testTruncationRestartsLiveTotals():Void
	{
		var names = new NameTable();
		names.setNativeNames(1, 1, ["T"]);
		var decoder = new AllocationDecoder(names, new NodeTable());
		decoder.acceptAllocations(1, [0, 1, 1, 10, -1]);
		var truncated:Dynamic = decoder.takeFramePayload(7);
		Assert.equals(7, truncated.truncated);
		Assert.equals(0, truncated.liveCount);
		decoder.acceptAllocations(1, [0, 2, 1, 30, -1, 1, 1]);
		var next:Dynamic = decoder.takeFramePayload(0);
		Assert.equals(1, next.liveCount);
		Assert.floatEquals(30.0, next.liveBytes);
	}

	function testLiveDeltasRetainAllocationStackAcrossFramesAndEpochs():Void
	{
		var names = new NameTable();
		var nodes = new NodeTable();
		names.setNativeNames(1, 1, ["Game.spawn", "Bullet"]);
		var decoder = new AllocationDecoder(names, nodes);
		decoder.acceptStacks(1, 0, [1, 1]);
		var node = nodes.child(0, names.viewerId(1));
		var type = names.viewerId(2);
		decoder.acceptAllocations(1, [0, 100, 2, 32, 0, 0, 101, 2, 32, 0]);
		var first:Dynamic = decoder.takeFramePayload(0);
		Assert.same([[type, node, 2, 64.0]], first.liveDeltas);
		// A resized buffer keeps its original allocation stack, even after native stack ids reset.
		decoder.acceptAllocations(2, [2, 100, 102, 80, 1, 101]);
		var next:Dynamic = decoder.takeFramePayload(0);
		Assert.same([[type, node, -1, 16.0]], next.liveDeltas);
		Assert.floatEquals(80.0, next.liveBytes);
		decoder.acceptAllocations(2, [1, 102]);
		var last:Dynamic = decoder.takeFramePayload(0);
		Assert.same([[type, node, -1, -80.0]], last.liveDeltas);
		Assert.equals(0, last.liveCount);
	}

	function testMoveOnlyFrameAndReusedObjectIdKeepLiveDeltas():Void
	{
		var names = new NameTable();
		names.setNativeNames(1, 1, ["T", "U"]);
		var decoder = new AllocationDecoder(names, new NodeTable());
		decoder.acceptAllocations(1, [0, 1, 1, 10, -1]);
		decoder.takeFramePayload(0);
		decoder.acceptAllocations(1, [2, 1, 2, 30]);
		Assert.isTrue(decoder.hasFrameData);
		var moved:Dynamic = decoder.takeFramePayload(0);
		Assert.same([[names.viewerId(1), 0, 0, 20.0]], moved.liveDeltas);
		decoder.acceptAllocations(1, [0, 2, 2, 40, -1]);
		var reused:Dynamic = decoder.takeFramePayload(0);
		var rows:Array<Array<Dynamic>> = reused.liveDeltas;
		rows.sort((a, b) -> Std.int(a[0]) - Std.int(b[0]));
		Assert.same([[names.viewerId(1), 0, -1, -30.0], [names.viewerId(2), 0, 1, 40.0]], rows);
		Assert.equals(1, reused.liveCount);
		Assert.floatEquals(40.0, reused.liveBytes);
	}

	function testMalformedAllocationDataIsCounted():Void
	{
		var names = new NameTable();
		var decoder = new AllocationDecoder(names, new NodeTable());
		decoder.acceptAllocations(1, [1, 5, 9, 9]);
		var payload:Dynamic = decoder.takeFramePayload(0);
		Assert.equals(2, payload.malformed);
	}
}
