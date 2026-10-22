package cases.textures;

import gx.assets.IWorkerAssetByteSource;
import gx.textures.IAsyncTextureRowReader;
import gx.textures.PngRowDecoder;
import gx.textures.PngTextureRowSource;
import gx.textures.TextureDecoderBudget;
import gx.textures.TextureWorkExecutor;
import gx.textures._internal.BackgroundPngRowReader;
import haxe.io.Bytes;
import support.PngFixture;
import support.PngFixture.PngSource;
import utest.Assert;
import utest.Test;

class BackgroundPngTest extends Test {
	#if ((cpp || neko) && !macro)
	static function until(done:Void->Bool):Void {
		var deadline = Sys.time() + 5;
		while (!done()) { if (Sys.time() >= deadline) throw "Background PNG test timed out"; Sys.sleep(.001); }
	}
	public function testPixelsAndChangingPartialRequests():Void {
		var executor = new TextureWorkExecutor(2, 4);
		try {
			for (channels in [3, 4]) for (phase in 0...5) {
				var encoded = PngFixture.encode(13, 19, channels, 17, null, phase), probe = new PngRowDecoder(new PngSource(encoded));
				var spec = probe.spec, core = probe.scratchBytes, stripBytes = spec.rowBytes * 3; probe.close();
				var input = new WorkerPngSource(encoded), budget = new TextureDecoderBudget(core + stripBytes); input.blockAt = 41;
				var reader = new BackgroundPngRowReader(input, spec, core, 65536, budget.tryReserve(core + stripBytes), executor, stripBytes);
				until(function() return reader.ready || reader.error != null); Assert.isNull(reader.error);
				Assert.equals(core + stripBytes, reader.decoderReservedBytes);
				var scratch = Bytes.alloc(stripBytes), expected = PngFixture.pixels(13, 19, channels, phase), row = 0;
				Assert.equals(0, reader.tryReadRows(0, 3, scratch));
				Assert.isTrue(input.entered.wait(3)); input.release.release();
				while (row < spec.height) {
					// Request three, then consume one: pending request size need not remain identical.
					var copied = 0;
					until(function() { copied = reader.tryReadRows(row, 1, scratch); return copied != 0; });
					Assert.equals(1, copied);
					for (i in 0...spec.rowBytes) {
						var channel = i % 4, pixel = row * spec.width + Std.int(i / 4);
						Assert.equals(channel == 3 && channels == 3 ? 255 : expected.get(pixel * channels + channel), scratch.get(i));
					}
					row++;
				}
				Assert.raises(function() reader.readRows(0, 1, scratch));
				reader.close(); reader.close();
				Assert.equals(0, budget.reservedBytes); Assert.equals(1, input.closedCount());
				Assert.equals(0, input.ownerReads());
			}
		} catch (error:Dynamic) { executor.shutdown(); throw error; }
		executor.shutdown();
	}
	public function testCancellationDuringReadRetainsReservationUntilWorkerStops():Void {
		var encoded = PngFixture.encode(8, 8), probe = new PngRowDecoder(new PngSource(encoded));
		var spec = probe.spec, core = probe.scratchBytes; probe.close();
		var executor = new TextureWorkExecutor(), input = new WorkerPngSource(encoded), budget = new TextureDecoderBudget(core + 32);
		input.blockAt = 41;
		var reader = new BackgroundPngRowReader(input, spec, core, 65536, budget.tryReserve(core + 32), executor, 32);
		until(function() return reader.ready);
		Assert.equals(0, reader.tryReadRows(0, 1, Bytes.alloc(32))); Assert.isTrue(input.entered.wait(3));
		reader.close(); reader.close();
		Assert.equals(core + 32, budget.reservedBytes); Assert.equals(0, input.closedCount());
		executor.shutdown(); // Accepted work must finish even after nonblocking shutdown.
		input.release.release(); until(function() return budget.reservedBytes == 0 && executor.pending == 0);
		Assert.equals(1, input.closedCount()); Assert.equals(0, input.concurrentCloses());
		Assert.isFalse(reader.ready); Assert.isNull(reader.error);
	}
	public function testReloadWaitsForSharedBudgetAndArrayPlanYields():Void {
		var encoded = PngFixture.encode(11, 17), probe = new PngRowDecoder(new PngSource(encoded));
		var spec = probe.spec, core = probe.scratchBytes; probe.close();
		var budget = new TextureDecoderBudget(core + 88), blocker = budget.tryReserve(1), executor = new TextureWorkExecutor();
		var inputs:Array<WorkerPngSource> = [], live = true;
		var recipe = new PngTextureRowSource(spec, core, budget, function(ready, failed) {
			var source = new WorkerPngSource(encoded); inputs.push(source); ready(source);
		}, function() return live, 65536, executor, 88);
		var first = recipe.open(), second = recipe.open();
		Assert.isFalse(first.ready); Assert.equals(0, inputs.length); blocker.release();
		until(function() return first.ready); Assert.isFalse(second.ready); Assert.equals(1, inputs.length);
		first.close(); until(function() return second.ready); second.close();
		var data = new gx.textures.TextureData(11, 17, null, false);
		@:privateAccess data.uploadOnly = true; @:privateAccess data.uploadSpec = spec; @:privateAccess data.rowSource = recipe;
		var texture = new gx.textures.Texture(data), family = new gx.textures.TextureArrayFamily("background-png"); family.addTexture(texture);
		var plan = new gx.textures._internal.TextureArrayPreparation(family), scratch = Bytes.alloc(88), expected = PngFixture.pixels(11, 17);
		while (!plan.complete) {
			var region:gx.textures._internal.TextureArrayPreparation.TextureArrayPreparationRegion = null;
			until(function() { region = plan.next(44, scratch); return region != null; });
			for (i in 0...44) Assert.equals(expected.get(Std.int(region.rect.y) * 44 + i), region.bytes.get(i));
			plan.acknowledge(region);
		}
		Assert.equals(0, budget.reservedBytes); Assert.equals(3, inputs.length);
		for (input in inputs) { Assert.equals(1, input.closedCount()); Assert.equals(0, input.ownerReads()); }
		plan.dispose(); family.dispose(); texture.dispose(); live = false; Assert.raises(recipe.open); executor.shutdown();
	}
	public function testLateSourceRevocationAndCorruption():Void {
		var encoded = PngFixture.encode(8, 8), probe = new PngRowDecoder(new PngSource(encoded));
		var spec = probe.spec, core = probe.scratchBytes; probe.close();
		var budget = new TextureDecoderBudget(core + 32), executor = new TextureWorkExecutor(), delivery:gx.assets.IAssetByteSource->Void = null;
		var recipe = new PngTextureRowSource(spec, core, budget, function(ready, failed) delivery = ready, function() return true, 65536, executor, 32);
		var reader = recipe.open(); Assert.isFalse(reader.ready); reader.close();
		var late = new WorkerPngSource(encoded); delivery(late);
		Assert.equals(1, late.closedCount()); Assert.equals(0, budget.reservedBytes); Assert.equals(0, executor.pending);
		var bad = encoded.sub(0, encoded.length); bad.set(bad.length - 1, bad.get(bad.length - 1) ^ 1);
		var input = new WorkerPngSource(bad), direct = new BackgroundPngRowReader(input, spec, core, 65536, budget.tryReserve(core + 32), executor, 32);
		until(function() return direct.ready); var row = 0, scratch = Bytes.alloc(32), failed = false;
		until(function() {
			try { if (direct.tryReadRows(row, 1, scratch) > 0) row++; } catch (_:Dynamic) failed = true;
			return failed;
		});
		Assert.equals(7, row); Assert.notNull(direct.error); Assert.equals(0, budget.reservedBytes);
		Assert.equals(1, input.closedCount()); direct.close(); executor.shutdown();
	}
	public function testBoundedExecutorAndConcurrentBudget():Void {
		var executor = new TextureWorkExecutor(2, 2), entered = new sys.thread.Lock(), release = new sys.thread.Lock();
		for (i in 0...2) Assert.isTrue(executor.submit(function() { entered.release(); release.wait(); }));
		Assert.isTrue(entered.wait(3)); Assert.isTrue(entered.wait(3));
		Assert.equals(2, executor.pending); Assert.isFalse(executor.submit(function() throw "must not run"));
		executor.shutdown(); Assert.isFalse(executor.accepting); Assert.isFalse(executor.submit(function() {}));
		release.release(); release.release(); until(function() return executor.pending == 0);
		var budget = new TextureDecoderBudget(7), done = new sys.thread.Lock(), worker = new TextureWorkExecutor(2, 2);
		for (i in 0...2) worker.submit(function() {
			for (j in 0...1000) {
				var lease = budget.tryReserve(7);
				if (lease != null) { lease.resize(3); lease.resize(7); lease.release(); lease.release(); }
			}
			done.release();
		});
		Assert.isTrue(done.wait(3)); Assert.isTrue(done.wait(3)); Assert.equals(0, budget.reservedBytes);
		Assert.equals(7, budget.peakReservedBytes); worker.shutdown();
	}
	public function testQueuedCancellationShutdownAndChangedLayout():Void {
		var encoded = PngFixture.encode(8, 8), probe = new PngRowDecoder(new PngSource(encoded));
		var spec = probe.spec, core = probe.scratchBytes; probe.close();
		var executor = new TextureWorkExecutor(1, 2), entered = new sys.thread.Lock(), release = new sys.thread.Lock();
		executor.submit(function() { entered.release(); release.wait(); }); Assert.isTrue(entered.wait(3));
		var budget = new TextureDecoderBudget(core + 32), input = new WorkerPngSource(encoded);
		var reader = new BackgroundPngRowReader(input, spec, core, 65536, budget.tryReserve(core + 32), executor, 32);
		Assert.isFalse(reader.ready); Assert.equals(2, executor.pending); reader.close();
		Assert.equals(core + 32, budget.reservedBytes); Assert.equals(0, input.closedCount());
		executor.shutdown(); release.release(); until(function() return executor.pending == 0);
		Assert.equals(0, budget.reservedBytes); Assert.equals(1, input.closedCount()); Assert.equals(0, input.ownerReads());
		// A closed executor fails explicitly, not by running a decoder on the owner or waiting forever.
		input = new WorkerPngSource(encoded);
		reader = new BackgroundPngRowReader(input, spec, core, 65536, budget.tryReserve(core + 32), executor, 32);
		Assert.isFalse(reader.ready); Assert.notNull(reader.error); Assert.equals(1, input.closedCount()); Assert.equals(0, budget.reservedBytes);
		executor = new TextureWorkExecutor(); input = new WorkerPngSource(PngFixture.encode(9, 8));
		reader = new BackgroundPngRowReader(input, spec, core, 65536, budget.tryReserve(core + 32), executor, 32);
		until(function() return reader.ready || reader.error != null); Assert.isFalse(reader.ready);
		Assert.equals(0, budget.reservedBytes); Assert.equals(1, input.closedCount()); reader.close(); executor.shutdown();
	}
	#else
	public function testUnsupportedTargetIsExplicit():Void Assert.isFalse(TextureWorkExecutor.supported);
	#end
}

#if ((cpp || neko) && !macro)
/** Test-only retained input. The marker promises exclusive transfer, not low fixture memory. */
class WorkerPngSource implements IWorkerAssetByteSource {
	public var length(get, never):Int;
	public var streaming(get, never):Bool;
	public var blockAt:Int = -1;
	public var entered = new sys.thread.Lock();
	public var release = new sys.thread.Lock();
	var bytes:Bytes;
	var mutex = new sys.thread.Mutex();
	var owner:sys.thread.Thread;
	var closed:Int = 0;
	var reading:Bool = false;
	var owners:Int = 0;
	var concurrent:Int = 0;
	function get_length():Int return bytes.length;
	function get_streaming():Bool return true;
	public function new(bytes:Bytes) { this.bytes = bytes; owner = sys.thread.Thread.current(); }
	public function readAt(offset:Int, destination:Bytes, at:Int, count:Int):Void {
		mutex.acquire(); reading = true; if (sys.thread.Thread.current() == owner) owners++;
		var invalid = closed != 0, block = blockAt >= 0 && offset >= blockAt; if (block) blockAt = -1; mutex.release();
		if (block) { entered.release(); release.wait(); }
		if (!invalid) destination.blit(at, bytes, offset, count);
		mutex.acquire(); reading = false; mutex.release();
		if (invalid) throw "Worker read closed input";
	}
	public function close():Void { mutex.acquire(); if (closed == 0) { closed++; if (reading) concurrent++; } mutex.release(); }
	public function closedCount():Int { mutex.acquire(); var value = closed; mutex.release(); return value; }
	public function ownerReads():Int { mutex.acquire(); var value = owners; mutex.release(); return value; }
	public function concurrentCloses():Int { mutex.acquire(); var value = concurrent; mutex.release(); return value; }
}
#end
