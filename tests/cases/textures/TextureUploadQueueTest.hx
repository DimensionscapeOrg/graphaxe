package cases.textures;

import gx.assets.IAssetByteSource;
import gx.assets.PackedTextureVariantFamily;
import gx.assets.BytesAssetSource;
import gx.assets.AssetManager;
import gx.assets.AssetCatalog;
import gx.assets.AssetCatalogEntry;
import gx.assets.AssetRef;
import gx.assets.AssetKind;
import gx.assets.PackedTextureVariant;
import gx.assets.IAssetBackend;
import gx.assets.IAssetByteSourceBackend;
import gx.audio.ISound;
import gx.display.BitmapData;
import gx.rendering.ITextureUploadContext;
import gx.rendering.ITextureUploadSession;
import gx.rendering.TextureUploadSpec;
import gx.textures.Texture;
import gx.textures.TextureData;
import gx.textures.TextureOptions;
import gx.textures.TextureStream;
import gx.textures.TextureStreamOptions;
import gx.textures.TextureUploadQueue;
import haxe.io.Bytes;
import support.Ktx2Fixture;
import utest.Assert;
import utest.Test;

class TextureUploadQueueTest extends Test
{
	#if ((cpp || neko) && !macro)
	static function pollUntil(done:Void->Bool):Void {
		// A poll can take 15 ms on Windows, whatever it is asked to sleep, and a test here needs some 360 of them
		var deadline = Sys.time() + 60;
		while (!done()) { if (Sys.time() >= deadline) throw "Background upload test timed out"; Sys.sleep(.001); }
	}
	public function testBackgroundQueuePixelParityAndOwnerThreadPublication():Void {
		var executor = new gx.textures.TextureWorkExecutor(), context = new UploadContext(), completed = false, errors:Array<Dynamic> = [];
		var queue = new TextureUploadQueue(function() return context, null, null, 64, 64, 8192, 16, 65536, 1048576, null, 1, executor);
		var bytes = support.PngFixture.encode(8, 17), source = new cases.textures.BackgroundPngTest.WorkerPngSource(bytes);
		var owner = sys.thread.Thread.current(), wrongThread = false;
		var ticket = queue.enqueuePng(source, null, function(_) { completed = true; wrongThread = sys.thread.Thread.current() != owner; }, errors.push);
		Assert.isTrue(ticket.backgroundDecode); Assert.isFalse(ticket.sourcePrepared); Assert.equals(1, source.ownerReads());
		pollUntil(function() { queue.advance(); return completed || errors.length > 0; });
		Assert.equals(0, errors.length); Assert.isTrue(completed); Assert.isFalse(wrongThread);
		Assert.equals(0, context.threadViolations); Assert.isTrue(ticket.ready); Assert.isTrue(ticket.sourcePrepared);
		Assert.equals(bytes.length + 33., ticket.encodedBytesRead); Assert.equals(1, source.ownerReads());
		Assert.equals(1, source.closedCount()); Assert.equals(0, queue.decoderAllocatedBytes);
		var expected = support.PngFixture.pixels(8, 17), at = 0;
		for (strip in context.submitted) for (i in 0...strip.length) Assert.equals(expected.get(at++), strip.get(i));
		Assert.equals(expected.length, at); queue.dispose(); executor.shutdown();
	}
	public function testBackgroundCancellationAndGenerationLossDoNotWaitForIO():Void {
		var executor = new gx.textures.TextureWorkExecutor(), context = new UploadContext(), completed = 0, errors = 0, lost = 0;
		var queue = new TextureUploadQueue(function() return context, null, null, 32, 32, 8192, 16, 65536, 147567, null, 1, executor, 32);
		var bytes = support.PngFixture.encode(8, 8), source = new cases.textures.BackgroundPngTest.WorkerPngSource(bytes); source.blockAt = 41;
		var ticket = queue.enqueuePng(source, null, function(_) completed++, function(_) errors++, function() lost++);
		pollUntil(function() { queue.advance(); return ticket.sourcePrepared; });
		queue.advance(); Assert.isTrue(source.entered.wait(3));
		// The worker is blocked inside a real read. These owner calls must still return, without
		// closing that input or giving its bytes to another decoder prematurely.
		queue.advance(); context.generation++; queue.advance();
		Assert.isTrue(ticket.cancelled); Assert.equals(1, lost); Assert.equals(0, errors); Assert.equals(0, completed);
		Assert.equals(147567, queue.decoderAllocatedBytes); Assert.equals(0, source.closedCount());
		queue.dispose(); Assert.equals(147567, queue.decoderAllocatedBytes);
		source.release.release(); pollUntil(function() return queue.decoderAllocatedBytes == 0);
		Assert.equals(1, source.closedCount()); Assert.equals(0, source.concurrentCloses()); executor.shutdown();
	}
	public function testBackgroundBurstSharesBudgetAndExplicitSelection():Void {
		var executor = new gx.textures.TextureWorkExecutor(2, 2), context = new UploadContext(), completed = 0, errors:Array<Dynamic> = [];
		var queue = new TextureUploadQueue(function() return context, null, null, 32, 32, 32768, 64, 65536, 147567, null, 1, executor, 32);
		var bytes = support.PngFixture.encode(8, 10), tickets:Array<gx.textures.TextureUploadQueue.TextureUploadTicket> = [];
		for (i in 0...36) tickets.push(queue.enqueuePng(new cases.textures.BackgroundPngTest.WorkerPngSource(bytes), null, function(_) completed++, errors.push));
		Assert.equals(36, queue.waitingDecoderCount);
		pollUntil(function() {
			queue.advance();
			Assert.isTrue(queue.decoderAllocatedBytes <= 147567); Assert.isTrue(queue.lastUploadedBytes <= 32);
			Assert.isTrue(queue.lastDecoderStarts <= 1); return completed == 36 || errors.length > 0;
		});
		Assert.equals(0, errors.length); Assert.equals(36, completed); Assert.equals(0, queue.decoderAllocatedBytes);
		Assert.equals(0, context.threadViolations); for (ticket in tickets) Assert.isTrue(ticket.backgroundDecode);
		queue.dispose();
		// Ordinary providers do not acquire a worker promise just because they are streaming.
		queue = new TextureUploadQueue(function() return context, null, null, 32, 32, 4096, 16, 65536, 147567, null, 1, executor);
		var ticket = queue.enqueuePng(new support.PngFixture.PngSource(bytes), null, function(_) {}, errors.push);
		Assert.isFalse(ticket.backgroundDecode); ticket.cancel(); queue.dispose();
		// An explicitly tiny allowance still supports the existing synchronous decoder.
		queue = new TextureUploadQueue(function() return context, null, null, 32, 32, 4096, 16, 65536, 147535, null, 1, executor);
		ticket = queue.enqueuePng(new cases.textures.BackgroundPngTest.WorkerPngSource(bytes), null, function(_) {}, errors.push);
		Assert.isFalse(ticket.backgroundDecode); ticket.cancel(); queue.dispose(); executor.shutdown();
	}
	public function testPrefetchedCapabilityErrorKeepsItsDecodeStage():Void {
		var executor = new gx.textures.TextureWorkExecutor();
		for (afterData in [false, true]) {
			var context = new UploadContext(), errors:Array<Dynamic> = [], completed = false;
			var queue = new TextureUploadQueue(function() return context, null, null, 256, 256, 8192, 16, 65536, 1048576, null, 1, executor);
			var png = support.PngFixture.encode(8, 1), at = afterData ? png.length - 12 : 33, combined = new haxe.io.BytesBuffer();
			combined.addBytes(png, 0, at);
			combined.add(support.PngFixture.chunk("tRNS", Bytes.ofHex("000100020003")));
			combined.addBytes(png, at, png.length - at);
			var input = new cases.textures.BackgroundPngTest.WorkerPngSource(combined.getBytes());
			var ticket = queue.enqueuePng(input, null, function(_) completed = true, errors.push);
			queue.advance();
			// Finish the native job before the owner polls again: the final strip can fail
			// before ready is ever observed, but must not be mistaken for a startup miss.
			pollUntil(function() return input.closedCount() == 1 && executor.pending == 0);
			queue.advance(); Assert.equals(1, errors.length); Assert.isFalse(completed);
			Assert.isTrue(Std.isOfType(errors[0], gx.textures.PngRowDecoder.PngRowUnsupported));
			Assert.equals(afterData, ticket.sourcePrepared); Assert.equals(0, context.allocations);
			Assert.equals(0, queue.decoderAllocatedBytes); queue.dispose();
		}
		executor.shutdown();
	}
	#end
	public function testPngStartupQuotaIsIndependentOfMemoryAndUploadLimits():Void {
		if (!gx.textures.PngRowDecoder.supported) { Assert.isFalse(gx.textures.PngRowDecoder.supported); return; }
		for (limit in [1, 3]) {
			var context = new UploadContext(), queue = new TextureUploadQueue(function() return context, null, null, 32, 32, 8192, 32, 65536, 1048576, null, limit);
			for (i in 0...6) queue.enqueuePng(new support.PngFixture.PngSource(support.PngFixture.encode(8, 10)), null, null, function(error) throw error);
			Assert.equals(0, context.allocations); Assert.equals(0, queue.decoderAllocatedBytes);
			Assert.equals(0, queue.advance()); Assert.equals(limit, queue.lastDecoderStarts); Assert.equals(limit, context.allocations);
			Assert.equals(6 - limit, queue.waitingDecoderCount); Assert.equals(147535 * limit, queue.decoderAllocatedBytes);
			queue.dispose(); Assert.equals(0, queue.decoderAllocatedBytes);
		}
		var context = new UploadContext(), queue = new TextureUploadQueue(function() return context, null, null, 32, 32, 8192, 1);
		var bytes = support.PngFixture.encode(8, 10), first = queue.enqueuePng(new support.PngFixture.PngSource(bytes), null, null, null);
		var rejected = new support.PngFixture.PngSource(bytes);
		Assert.raises(function() queue.enqueuePng(rejected, null, null, null)); Assert.equals(1, rejected.closed);
		Assert.equals(1, queue.waitingDecoderCount); Assert.equals(320, queue.pendingBytes);
		first.cancel(); queue.advance(); Assert.equals(0, queue.waitingDecoderCount); Assert.equals(0, queue.pendingBytes); queue.dispose();
		queue = new TextureUploadQueue(function() return context, null, null, 32, 32, 8192, 32, 65536, 100);
		rejected = new support.PngFixture.PngSource(bytes);
		Assert.raises(function() queue.enqueuePng(rejected, null, null, null), gx.textures.PngRowDecoder.PngRowUnsupported);
		Assert.equals(1, rejected.closed); Assert.equals(0, queue.waitingDecoderCount); Assert.equals(0, queue.decoderAllocatedBytes); queue.dispose();
	}
	public function testPngBurstWaitsWithoutBitmapFallbackAndRecovers():Void {
		if (!gx.textures.PngRowDecoder.supported) { Assert.isFalse(gx.textures.PngRowDecoder.supported); return; }
		var context = new UploadContext(), queue = new TextureUploadQueue(function() return context, null, null, 32, 32, 32768, 64, 65536, 147535);
		var backend = new UploadBackend(support.PngFixture.encode(8, 10)); backend.allowBitmap = true;
		var assets = new AssetManager(backend), options = new TextureStreamOptions(); options.uploadQueue = queue; options.pngRowUploads = true;
		var stream = new TextureStream(assets, options);
		for (i in 0...36) { stream.addPath("burst" + i, "burst.png"); stream.request("burst" + i); }
		Assert.equals(36, queue.waitingDecoderCount); Assert.equals(0, queue.decoderAllocatedBytes); Assert.equals(0, context.allocations);
		context.active = true; Assert.equals(0, queue.advance()); Assert.equals(0, queue.decoderAllocatedBytes);
		Assert.equals(36, queue.waitingDecoderCount); context.active = false;
		for (source in backend.openedSources) Assert.equals(33, source.readBytes);
		var blocker = queue.decoderBudget.tryReserve(queue.maxDecoderBytes);
		for (i in 0...5) { Assert.equals(0, queue.advance()); Assert.equals(0, queue.lastDecoderStarts); }
		Assert.equals(0, backend.bitmapLoads); Assert.equals(0, context.allocations);
		for (i in [1, 17, 35]) stream.release("burst" + i);
		queue.advance(); Assert.equals(33, queue.waitingDecoderCount);
		for (i in [1, 17, 35]) { Assert.equals(1, backend.openedSources[i].closed); Assert.equals(33, backend.openedSources[i].readBytes); }
		blocker.release();
		function drain():Void {
			for (i in 0...1000) {
				Assert.isTrue(queue.advance() <= 32); Assert.isTrue(queue.lastDecoderStarts <= 1);
				Assert.isTrue(queue.decoderAllocatedBytes <= queue.maxDecoderBytes);
				if (i == 11) Assert.isTrue(stream.residentCount > 0); // Waiting entries cannot starve the active decoder.
				if (stream.residentCount == 33) break;
			}
			Assert.equals(33, stream.residentCount); Assert.equals(0, stream.loadingCount);
			Assert.equals(0, queue.decoderAllocatedBytes); Assert.equals(0, queue.waitingDecoderCount); Assert.equals(0, backend.bitmapLoads);
			for (i in 0...36) if (i != 1 && i != 17 && i != 35) {
				var entry = stream.getEntry("burst" + i);
				Assert.equals("png-rows", entry.loadPath); Assert.isNull(entry.fallbackReason); Assert.isNull(entry.texture.data.pixels);
				Assert.isTrue(entry.texture.data.rowSource.valid);
			}
		}
		drain(); context.generation++; queue.advance(); Assert.equals(0, stream.residentCount); drain();
		stream.dispose(); queue.advance(); Assert.equals(0, queue.pendingBytes); Assert.equals(0, queue.residentBytes);
		Assert.equals(0, queue.decoderAllocatedBytes); for (source in backend.openedSources) Assert.equals(1, source.closed);
		queue.dispose(); assets.dispose();
	}
	public function testGenerationLossDuringDecodePreservesWaitingPngJobs():Void {
		if (!gx.textures.PngRowDecoder.supported) { Assert.isFalse(gx.textures.PngRowDecoder.supported); return; }
		var context = new UploadContext(), queue = new TextureUploadQueue(function() return context, null, null, 32, 32, 4096, 16, 65536, 147535);
		var backend = new UploadBackend(support.PngFixture.encode(8, 10)), assets = new AssetManager(backend);
		var options = new TextureStreamOptions(); options.uploadQueue = queue; options.pngRowUploads = true;
		var stream = new TextureStream(assets, options);
		for (id in ["first", "waiting"]) { stream.addPath(id, "test.png"); stream.request(id); }
		queue.advance(); queue.advance(); Assert.equals(1, queue.waitingDecoderCount); Assert.equals(0, stream.residentCount);
		context.generation++; queue.advance(); Assert.equals(1, backend.openedSources[0].closed);
		for (i in 0...40) queue.advance();
		Assert.equals(2, stream.residentCount); Assert.equals(0, stream.loadingCount); Assert.equals(0, backend.bitmapLoads);
		Assert.equals(3, backend.opens); Assert.equals(0, queue.decoderAllocatedBytes); Assert.equals(0, queue.pendingBytes);
		Assert.equals(640, queue.residentBytes); stream.dispose(); queue.advance(); queue.dispose(); assets.dispose();
	}
	public function testDeferredPngStartupFallbackAndCancellationAreDistinct():Void {
		if (!gx.textures.PngRowDecoder.supported) { Assert.isFalse(gx.textures.PngRowDecoder.supported); return; }
		var original = support.PngFixture.encode(8, 10);
		for (kind in ["unsupported", "corrupt", "late-unsupported"]) {
			var out = new haxe.io.BytesOutput(); out.write(original.sub(0, 33));
			if (kind != "late-unsupported") out.write(support.PngFixture.chunk(kind == "corrupt" ? "tEXt" : "tRNS", Bytes.alloc(6)));
			if (kind == "late-unsupported") {
				out.write(original.sub(33, original.length - 45)); out.write(support.PngFixture.chunk("tRNS", Bytes.alloc(6)));
				out.write(original.sub(original.length - 12, 12));
			} else out.write(original.sub(33, original.length - 33));
			var bytes = out.getBytes(); if (kind == "corrupt") bytes.set(47, bytes.get(47) ^ 1);
			var context = new UploadContext(), queue = new TextureUploadQueue(function() return context);
			var backend = new UploadBackend(bytes); backend.allowBitmap = true;
			var assets = new AssetManager(backend), options = new TextureStreamOptions(); options.uploadQueue = queue; options.pngRowUploads = true;
			var stream = new TextureStream(assets, options); stream.addPath("png", "test.png"); stream.request("png");
			Assert.equals(0, backend.bitmapLoads); Assert.equals(0, queue.decoderAllocatedBytes);
			for (i in 0...4) queue.advance();
			if (kind == "unsupported") {
				Assert.equals(1, backend.bitmapLoads); Assert.equals(1, stream.residentCount); Assert.equals(0, context.allocations);
				Assert.notNull(stream.getEntry("png").fallbackReason);
			} else { Assert.equals(0, backend.bitmapLoads); Assert.equals(0, stream.residentCount); Assert.notNull(stream.getEntry("png").lastError); }
			Assert.equals(0, queue.decoderAllocatedBytes); Assert.equals(0, stream.loadingCount);
			stream.dispose(); queue.dispose(); assets.dispose();
		}
		var context = new UploadContext(), queue = new TextureUploadQueue(function() return context), errors = 0;
		var input = new support.PngFixture.PngSource(original);
		var ticket = queue.enqueuePng(input, null, null, function(_) errors++);
		input.onRead = function(offset) { if (offset == 0) ticket.cancel(); };
		queue.advance(); queue.advance(); Assert.equals(0, errors); Assert.equals(1, input.closed); Assert.equals(0, context.allocations);
		Assert.equals(0, queue.decoderAllocatedBytes); Assert.equals(0, queue.pendingBytes); queue.dispose();
	}
	public function testExplicitDecoderBudgetCanBeSharedAcrossQueues():Void {
		if (!gx.textures.PngRowDecoder.supported) { Assert.isFalse(gx.textures.PngRowDecoder.supported); return; }
		var context = new UploadContext(), budget = new gx.textures.TextureDecoderBudget(290000);
		var first = new TextureUploadQueue(function() return context, null, null, 64, 64, 4096, 256, 65536, 0, budget);
		var second = new TextureUploadQueue(function() return context, null, null, 64, 64, 4096, 256, 65536, 0, budget);
		var bytes = support.PngFixture.encode(8, 10);
		var ticket = first.enqueuePng(new support.PngFixture.PngSource(bytes), null, null, null);
		Assert.equals(0, budget.reservedBytes); first.advance();
		Assert.equals(290000, first.maxDecoderBytes); Assert.equals(first.decoderAllocatedBytes, second.decoderAllocatedBytes);
		var waiting = new support.PngFixture.PngSource(bytes);
		second.enqueuePng(waiting, null, null, null); second.advance();
		Assert.equals(33, waiting.readBytes); Assert.equals(0, waiting.closed); Assert.equals(1, second.waitingDecoderCount);
		ticket.cancel(); second.advance();
		first.dispose(); Assert.isTrue(budget.reservedBytes > 0); second.dispose(); Assert.equals(0, budget.reservedBytes);
		var reentrant = new TextureUploadQueue(function() return context), input = new support.PngFixture.PngSource(bytes);
		input.onRead = function(offset) { if (offset == 0) reentrant.dispose(); };
		Assert.raises(function() reentrant.enqueuePng(input, null, null, null));
		Assert.equals(1, input.closed); Assert.equals(0, reentrant.decoderAllocatedBytes);
	}
	public function testPngQueueBudgetsCancellationAndAtomicFailure():Void {
		if (!gx.textures.PngRowDecoder.supported) { Assert.isFalse(gx.textures.PngRowDecoder.supported); return; }
		var bytes = support.PngFixture.encode(8, 10);
		var expected = support.PngFixture.pixels(8, 10);
		var context = new UploadContext(), queue = new TextureUploadQueue(function() return context, null, null, 32, 32, 4096, 10, 65536, 290000);
		var source = new support.PngFixture.PngSource(bytes), completed = 0, errors = 0;
		var ticket = queue.enqueuePng(source, null, function(_) completed++, function(_) errors++);
		Assert.equals(0, queue.decoderAllocatedBytes);
		var waiting = new support.PngFixture.PngSource(bytes);
		// One decoder fits, two do not. The second remains in this same queue without a codec.
		var waitingTicket = queue.enqueuePng(waiting, null, null, null);
		Assert.equals(0, queue.advance());
		Assert.isTrue(queue.decoderAllocatedBytes > 0 && queue.decoderAllocatedBytes <= queue.maxDecoderBytes);
		Assert.equals(1, queue.waitingDecoderCount); Assert.equals(33, waiting.readBytes);
		waitingTicket.cancel(); Assert.equals(1, waiting.closed);
		for (y in 0...10) {
			Assert.equals(32, queue.advance());
			for (i in 0...32) Assert.equals(expected.get(y * 32 + i), context.submitted[y].get(i));
			if (y < 9) Assert.isNull(ticket.texture);
		}
		Assert.equals(1, completed); Assert.equals(0, errors); Assert.equals(0, queue.decoderAllocatedBytes);
		Assert.equals(bytes.length + 33, ticket.encodedBytesRead); Assert.equals(1, source.closed);
		Assert.isNull(ticket.texture.data.pixels); Assert.isTrue(ticket.texture.data.uploadOnly);
		Assert.isFalse(ticket.texture.data.premultipliedAlpha);
		var resident = ticket.texture;
		source = new support.PngFixture.PngSource(bytes);
		var cancelled = queue.enqueuePng(source, null, function(_) completed++, function(_) errors++);
		queue.advance(); cancelled.cancel(); Assert.equals(0, queue.decoderAllocatedBytes); Assert.equals(1, source.closed);
		queue.advance(); Assert.equals(0, queue.pendingBytes); Assert.isFalse(resident.data.disposed);
		// The IEND CRC is only checked at the final strip, after previous strips reached hidden GPU storage.
		var damaged = bytes.sub(0, bytes.length); damaged.set(damaged.length - 1, damaged.get(damaged.length - 1) ^ 1);
		var failed = queue.enqueuePng(new support.PngFixture.PngSource(damaged), null, function(_) completed++, function(_) errors++);
		for (i in 0...12) queue.advance();
		Assert.isTrue(failed.cancelled); Assert.isNull(failed.texture); Assert.equals(1, errors); Assert.equals(1, completed);
		Assert.equals(0, queue.decoderAllocatedBytes); Assert.equals(0, queue.pendingBytes); Assert.isFalse(resident.data.disposed);
		ticket.cancel(); queue.advance(); queue.dispose(); Assert.equals(0, queue.residentBytes);
	}
	public function testOptInPngStreamRecoveryCancellationAndFallback():Void {
		if (!gx.textures.PngRowDecoder.supported) { Assert.isFalse(gx.textures.PngRowDecoder.supported); return; }
		var context = new UploadContext(), queue = new TextureUploadQueue(function() return context, null, null, 32, 32, 4096);
		var backend = new UploadBackend(support.PngFixture.encode(8, 10)), assets = new AssetManager(backend);
		var options = new TextureStreamOptions(); options.uploadQueue = queue; options.pngRowUploads = true;
		var stream = new TextureStream(assets, options), published = stream.addPath("png", "part.png"), placeholder = published.data;
		stream.request("png"); Assert.equals("png-rows", stream.getEntry("png").loadPath);
		for (i in 0...10) { queue.advance(); Assert.isTrue(published.data == placeholder); }
		queue.advance(); Assert.equals(1, stream.residentCount); Assert.isNull(published.data.pixels);
		Assert.equals(0, backend.bitmapLoads); Assert.equals(1, backend.opens);
		Assert.isTrue(published.data.rowSource.valid); Assert.isTrue(gx.textures.TexturePayloadSnapshot.canBorrow(published.data));
		var replica = new gx.textures.TextureReplica(published.data), family = new gx.textures.TextureArrayFamily("png-stream");
		family.addTexture(replica.texture); var plan = new gx.textures._internal.TextureArrayPreparation(family);
		var scratch = Bytes.alloc(32), expected = support.PngFixture.pixels(8, 10), total = 0;
		while (!plan.complete) {
			var region = plan.next(32, scratch); Assert.notNull(region);
			Assert.isTrue(plan.decoderReservedBytes > 0); Assert.equals(plan.decoderReservedBytes, queue.decoderAllocatedBytes);
			for (i in 0...32) Assert.equals(expected.get(total + i), region.bytes.get(i));
			total += 32; plan.acknowledge(region);
		}
		Assert.equals(320, total); Assert.equals(0, queue.decoderAllocatedBytes); Assert.equals(0, plan.decoderReservedBytes);
		Assert.isNull(replica.texture.data.pixels); plan.dispose(); family.dispose(); replica.dispose();
		Assert.equals(2, backend.opens);
		context.generation++; queue.advance(); Assert.equals(0, stream.residentCount);
		for (i in 0...12) queue.advance(); Assert.equals(1, stream.residentCount); Assert.equals(3, backend.opens);
		stream.release("png"); stream.evict("png"); queue.advance();
		stream.request("png"); queue.advance(); stream.release("png"); queue.advance();
		Assert.equals(0, stream.loadingCount); Assert.equals(0, queue.decoderAllocatedBytes); Assert.equals(0, stream.residentCount);
		stream.dispose(); queue.dispose(); assets.dispose();
		backend = new UploadBackend(support.PngFixture.encode(8, 10)); backend.deferOpen = true;
		assets = new AssetManager(backend); options = new TextureStreamOptions(); options.uploadQueue = new TextureUploadQueue(function() return context);
		options.pngRowUploads = true; queue = options.uploadQueue; stream = new TextureStream(assets, options);
		stream.addPath("late", "late.png"); stream.request("late"); stream.release("late");
		var late = new support.PngFixture.PngSource(support.PngFixture.encode(8, 10)); backend.pendingOpen(late);
		Assert.equals(1, late.closed); Assert.equals(0, late.readBytes); Assert.equals(0, stream.loadingCount);
		stream.dispose(); queue.dispose(); assets.dispose();
		// Unsupported options are visibly compatibility loads; corrupt supported data is not.
		for (unsupported in [false, true]) {
			context = new UploadContext(); queue = new TextureUploadQueue(function() return context);
			var bytes = support.PngFixture.encode(8, 10);
			if (!unsupported) bytes.set(29, bytes.get(29) ^ 1);
			backend = new UploadBackend(bytes); backend.allowBitmap = true; assets = new AssetManager(backend);
			options = new TextureStreamOptions(); options.uploadQueue = queue; options.pngRowUploads = true;
			if (unsupported) options.defaultTextureOptions.mipMapping = true;
			stream = new TextureStream(assets, options); stream.addPath("png", "part.png"); stream.request("png");
			if (unsupported) {
				Assert.equals(1, backend.bitmapLoads); Assert.notNull(stream.getEntry("png").fallbackReason);
				Assert.equals("whole-payload", stream.getEntry("png").loadPath); Assert.equals(1, stream.residentCount);
			} else { Assert.equals(0, backend.bitmapLoads); Assert.notNull(stream.getEntry("png").lastError); }
			stream.dispose(); queue.dispose(); assets.dispose();
		}
	}

	public function testStreamSuppliesAndRevokesIndependentPixelAndBlockReloads():Void {
		for(raw in [false,true]) {
		var context=new UploadContext(),queue=new TextureUploadQueue(function()return context,null,null,64,64,4096);
		var assets=new AssetManager(new UploadBackend(raw ? Ktx2Fixture.rgbaColors(16,16) : Ktx2Fixture.bc7Colors(16,16))),options=new TextureStreamOptions(0,0,MANUAL,false);
		options.uploadQueue=queue;var stream=new TextureStream(assets,options),published=stream.addKtx2Level("part","part.ktx2",0);
		stream.request("part");for(i in 0...20)queue.advance();var original=published.data;
		Assert.isTrue(original.rowSource!=null && original.rowSource.valid);Assert.isTrue(gx.textures.TexturePayloadSnapshot.canBorrow(original));
		Assert.isNull(original.compressed);Assert.isNull(original.pixels);
		var replica=new gx.textures.TextureReplica(original),family=new gx.textures.TextureArrayFamily("stream-reload");family.addTexture(replica.texture);
		var plan=new gx.textures._internal.TextureArrayPreparation(family),scratch=Bytes.alloc(64),total=0;
		while(!plan.complete){var part=plan.next(64,scratch);Assert.notNull(part);total+=part.byteLength;plan.acknowledge(part);}
		Assert.equals(raw ? 1024 : 256,total);Assert.isNull(replica.texture.data.pixels);var invalidated=0;
		var placement=new gx.textures.TexturePlacement(original,replica.texture,new gx.math.Rectangle(0,0,16,16),function()invalidated++);
		original.setPlacement(placement);Assert.isTrue(placement.valid);stream.remove("part");
		Assert.isFalse(placement.valid);Assert.equals(1,invalidated);Assert.isFalse(original.disposed);
		queue.advance();Assert.isTrue(original.disposed);Assert.isFalse(replica.texture.data.rowSource.valid);
		plan.dispose();placement.retire();family.dispose();replica.dispose();stream.dispose();queue.dispose();assets.dispose();
		}
	}
	public function testCompressedStorageDescriptorsAndEdgeBlockBudgets():Void
	{
		var spec = new TextureUploadSpec(9, 7, null, PackedTextureVariantFamily.BC7, 0x8E8C);
		Assert.equals(48, spec.rowBytes); Assert.equals(2, spec.rowCount); Assert.equals(96, spec.byteLength);
		Assert.isTrue(spec.isCompressed); Assert.equals(4, spec.blockWidth); Assert.equals(4, spec.blockHeight);
		for (format in [0x8E8C, 0x8E8D]) Assert.equals(16, new TextureUploadSpec(1, 1, null, PackedTextureVariantFamily.BC7, format).byteLength);
		var dimensions = [4,4, 5,4, 5,5, 6,5, 6,6, 8,5, 8,6, 8,8, 10,5, 10,6, 10,8, 10,10, 12,10, 12,12];
		for (i in 0...28)
		{
			var format = (i & 1) == 0 ? 0x93B0 + (i >> 1) : 0x93D0 + (i >> 1);
			spec = new TextureUploadSpec(17, 13, null, PackedTextureVariantFamily.ASTC, format);
			Assert.equals(dimensions[(i >> 1) * 2], spec.blockWidth);
			Assert.equals(dimensions[(i >> 1) * 2 + 1], spec.blockHeight);
			Assert.equals(Math.ceil(17 / spec.blockWidth) * Math.ceil(13 / spec.blockHeight) * 16, spec.byteLength);
		}
		Assert.raises(function() new TextureUploadSpec(4, 4, null, PackedTextureVariantFamily.BC7, 0x93B0));
		Assert.raises(function() new TextureUploadSpec(4, 4, null, PackedTextureVariantFamily.ASTC, 0x93BE));
		Assert.raises(function() new TextureUploadSpec(4, 4, null, PackedTextureVariantFamily.ASTC, 0x93CF));
		Assert.raises(function() new TextureUploadSpec(4, 4, null, PackedTextureVariantFamily.RAW, 0x8E8C));
		Assert.raises(function() new TextureUploadSpec(2147483647, 2147483647, null, PackedTextureVariantFamily.BC7, 0x8E8C));
	}

	public function testCompressedQueueReadsOnlyWholeBlockRowsAndPublishesFormatMetadata():Void
	{
		for (format in [145, 146, 157, 166, 183, 184])
		{
			var bytes = Ktx2Fixture.rgba(17, 13, 1, format);
			var reader = new gx.textures.Ktx2Reader(new BytesAssetSource(bytes));
			var spec = new TextureUploadSpec(17, 13, null, reader.family, reader.internalFormat);
			var context = new UploadContext();
			// An odd budget must not split a block row or round up beyond its allowance.
			var queue = new TextureUploadQueue(function() return context, null, null, spec.rowBytes + 7, spec.rowBytes + 7, 4096);
			var source = new RowSource(bytes), completed = 0;
			var ticket = queue.enqueueKtx2(source, 0, null, function(_) completed++, function(e) throw e);
			Assert.equals(spec.byteLength, queue.pendingBytes); Assert.equals(0, queue.advance());
			for (row in 0...spec.rowCount)
			{
				Assert.equals(spec.rowBytes, queue.advance()); Assert.equals(row + 1, context.submitted.length);
				Assert.equals(spec.rowBytes, context.submitted[row].length);
				for (p in 0...spec.rowBytes) Assert.equals((row * spec.rowBytes + p) & 255, context.submitted[row].get(p));
				if (row + 1 < spec.rowCount) Assert.isNull(ticket.texture);
			}
			Assert.equals(1, completed); Assert.isTrue(ticket.ready && ticket.texture.data.isCompressed());
			Assert.isNull(ticket.texture.data.pixels); Assert.isNull(ticket.texture.data.compressed);
			Assert.equals(spec.byteLength, ticket.texture.data.uploadSpec.byteLength);
			Assert.equals(spec.byteLength, queue.residentBytes); Assert.equals(1, source.closed);
			var family = new gx.textures.TextureArrayFamily("guard");
			Assert.raises(function() family.addTexture(ticket.texture)); Assert.equals(-1, family.width);
			Assert.raises(function() family.addTextureDataBatch([ticket.texture.data])); Assert.equals(-1, family.width);
			family.dispose(); ticket.cancel(); queue.advance(); Assert.equals(0, queue.residentBytes); queue.dispose();
		}
	}

	public function testCompressedSupportFallbackPreservesAuthoredMipChains():Void
	{
		var context = new UploadContext(); var queue = new TextureUploadQueue(function() return context, null, null, 32, 32, 512);
		var assets = new AssetManager(new UploadBackend(Ktx2Fixture.rgba(8, 4, 4, 145)));
		var options = new TextureStreamOptions(0, 0, MANUAL, false); options.uploadQueue = queue;
		var stream = new TextureStream(assets, options); var texture = stream.addKtx2Level("ship", "ship.ktx2", 0);
		stream.request("ship"); Assert.equals("compressed-blocks", stream.getEntry("ship").loadPath);
		queue.advance(); queue.advance(); Assert.equals(1, stream.residentCount); Assert.equals(32, stream.residentBytes);
		Assert.isTrue(texture.data.isCompressed()); Assert.isNull(texture.data.compressed);
		stream.dispose(); queue.advance();
		context.compressedSupport = false;
		stream = new TextureStream(assets, options); texture = stream.addKtx2Level("ship", "ship.ktx2", 0); stream.request("ship");
		Assert.equals("whole-payload", stream.getEntry("ship").loadPath); Assert.equals(1, stream.residentCount);
		Assert.equals(1, texture.data.compressed.levels.length); stream.dispose();
		context.compressedSupport = true;
		// addPath's authored mip chain must not silently become a single streamed level.
		stream = new TextureStream(assets, options); texture = stream.addPath("chain", "ship.ktx2"); stream.request("chain");
		Assert.equals("whole-payload", stream.getEntry("chain").loadPath);
		Assert.equals(4, texture.data.compressed.levels.length); stream.dispose();
		var failures = 0, source = new RowSource(Ktx2Fixture.rgba(8, 4, 1, 145)); context.compressedSupport = false;
		queue.enqueueKtx2(source, 0, null, function(_) Assert.fail(), function(_) failures++); queue.advance();
		Assert.equals(1, failures); Assert.equals(1, source.closed); Assert.equals(0, queue.pendingBytes);
		queue.dispose(); assets.dispose();
	}

	public function testCookedAssetRefsStreamAndReleaseThroughTheUploadQueue():Void
	{
		var context = new UploadContext();
		var queue = new TextureUploadQueue(function() return context, null, null, 32, 32, 512);
		var backend = new UploadBackend(Ktx2Fixture.rgba());
		var assets = new AssetManager(backend);
		var asset = new AssetCatalogEntry();
		asset.id = 0;
		asset.kind = AssetKind.TEXTURE;
		asset.logicalPath = "ship";
		asset.runtimePath = "ship.png";
		asset.textureVariants = [new PackedTextureVariant(PackedTextureVariantFamily.RGBA8_KTX2, "ship.ktx2")];
		assets.setCatalog(new AssetCatalog("test", [asset], [], []));
		var ref = new AssetRef<Texture>(0);
		var options = new TextureStreamOptions(0, 0, MANUAL, false);
		options.uploadQueue = queue;
		var stream = new TextureStream(assets, options);
		var texture = stream.addAssetRef("ship", ref);

		backend.deferOpen = true;
		stream.request("ship");
		stream.release("ship");
		var late = new RowSource(Ktx2Fixture.rgba());
		backend.pendingOpen(late);
		Assert.equals(1, late.closed);
		Assert.equals(0, stream.residentCount);

		backend.deferOpen = false;
		stream.request("ship");
		Assert.equals("rgba8-strips", stream.getEntry("ship").loadPath);
		for (_ in 0...5) queue.advance(); // Allocation, then four rows at 32 bytes per advance.
		Assert.equals(128, stream.residentBytes);
		Assert.isNull(texture.data.pixels);
		stream.release("ship");
		stream.evict("ship");
		queue.advance();
		Assert.equals(0, queue.residentBytes);
		stream.dispose();
		queue.dispose();
		assets.dispose();
	}

	public function testTypedLoadsShareOneBackingAndEvictionRespectsTheOtherConsumer():Void
	{
		for (streamFirst in [true, false])
		{
			var context = new UploadContext();
			var queue = new TextureUploadQueue(function() return context, null, null, 32, 32, 512);
			var backend = new UploadBackend(Ktx2Fixture.rgba());
			var assets = new AssetManager(backend);
			var asset = new AssetCatalogEntry();
			asset.id = 0;
			asset.kind = AssetKind.TEXTURE;
			asset.logicalPath = "ship";
			asset.runtimePath = "ship.ktx2";
			asset.textureVariants = [new PackedTextureVariant(PackedTextureVariantFamily.RGBA8_KTX2, "ship.ktx2")];
			assets.setCatalog(new AssetCatalog("test", [asset], [], []));
			var ref = new AssetRef<Texture>(0);
			var options = new TextureStreamOptions(0, 0, MANUAL, false);
			options.uploadQueue = queue;
			var stream = new TextureStream(assets, options);
			var view = stream.addAssetRef("ship", ref);
			var eager:Texture = null;
			function load() assets.load(ref, function(value) eager = value, function(error) throw error);
			if (streamFirst) { stream.request("ship"); load(); Assert.isNull(eager); }
			else { load(); stream.request("ship"); }
			for (_ in 0...5) queue.advance();
			Assert.notNull(eager);
			Assert.isTrue(view.data == eager.data);
			Assert.equals(1, backend.opens);
			Assert.isFalse(assets.evict(ref));
			if (streamFirst)
			{
				var old = eager.data;
				context.generation++;
				for (_ in 0...6) queue.advance();
				Assert.isTrue(old.disposed);
				Assert.isTrue(view.data == eager.data && eager.data != old);
				Assert.equals(2, backend.opens);
				Assert.equals(128, queue.residentBytes);
			}
			stream.release("ship");
			Assert.isTrue(stream.evict("ship"));
			Assert.isTrue(assets.get(ref) == eager);
			Assert.notNull(eager.data);
			Assert.isTrue(assets.evict(ref));
			Assert.isNull(eager.data);
			queue.advance();
			Assert.equals(0, queue.residentBytes);
			stream.dispose();
			assets.dispose();
			queue.dispose();
		}
	}

	public function testOptionsCloneAndDescriptorValidation():Void
	{
		var context = new UploadContext(); var queue = new TextureUploadQueue(function() return context);
		var options = new TextureStreamOptions(); options.chunkedUploads = false; options.uploadQueue = queue;
		var copy = options.clone(); Assert.isFalse(copy.chunkedUploads); Assert.isTrue(copy.uploadQueue == queue);
		options.chunkedUploads = true; Assert.isFalse(copy.chunkedUploads);
		Assert.raises(function() new TextureUploadSpec(0, 4));
		Assert.raises(function() new TextureUploadSpec(2147483647, 4));
		Assert.raises(function() new TextureUploadSpec(4, 4, new TextureOptions(1, true)));
		Assert.raises(function() new TextureUploadSpec(4, 4, new TextureOptions(Math.POSITIVE_INFINITY)));
		queue.dispose();
	}

	public function testAllocationIsSeparateAndPixelsStayUnpublishedUntilComplete():Void
	{
		var context = new UploadContext(), source = new RowSource();
		var queue = new TextureUploadQueue(function() return context, null, null, 32, 32, 512);
		var completed = 0;
		var ticket = queue.enqueueKtx2(source, 0, null, function(_) completed++, function(e) throw e);
		Assert.equals(128, queue.pendingBytes); Assert.equals(0, context.allocations);
		Assert.equals(0, queue.advance()); Assert.equals(1, context.allocations);
		Assert.isNull(ticket.texture); Assert.equals(0, completed);
		for (i in 0...3)
		{
			Assert.equals(32, queue.advance()); Assert.isNull(ticket.texture); Assert.equals(0, completed);
		}
		Assert.equals(32, queue.advance()); Assert.equals(1, completed); Assert.isTrue(ticket.ready);
		Assert.isNull(ticket.texture.data.pixels); Assert.equals(1, source.closed);
		Assert.equals(128, source.payloadBytes); Assert.equals(128, queue.residentBytes); Assert.equals(0, queue.pendingBytes);
		Assert.equals(0, queue.stagingAllocatedBytes); Assert.equals(32, queue.peakStagingBytes);
		ticket.cancel(); Assert.isFalse(ticket.texture.data.disposed); // GPU retirement is deferred.
		queue.advance(); Assert.equals(0, queue.residentBytes); Assert.isNull(ticket.texture); queue.dispose();
	}

	public function testConcurrentJobsShareOneBudgetAndReservationsIncludeOldBacking():Void
	{
		var context = new UploadContext(); var queue = new TextureUploadQueue(function() return context, null, null, 64, 64, 256);
		var first = queue.enqueueKtx2(new RowSource(), 0, null, function(_) {}, function(e) throw e);
		var second = queue.enqueueKtx2(new RowSource(), 0, null, function(_) {}, function(e) throw e);
		var rejected = new RowSource();
		Assert.raises(function() queue.enqueueKtx2(rejected, 0, null, function(_) {}, function(e) throw e));
		Assert.equals(1, rejected.closed); Assert.equals(256, queue.pendingBytes);
		for (i in 0...12) { Assert.isTrue(queue.advance() <= 64); if (first.ready && second.ready) break; }
		Assert.isTrue(first.ready && second.ready); Assert.equals(256, queue.residentBytes);
		Assert.isTrue(queue.stagingAllocatedBytes <= 64);
		first.cancel(); queue.advance(); Assert.equals(128, queue.residentBytes);
		queue.dispose(); Assert.equals(0, queue.pendingBytes); Assert.equals(0, queue.residentBytes);
	}

	public function testCancellationErrorsAndScopeGuards():Void
	{
		var context = new UploadContext(), active = false;
		var queue = new TextureUploadQueue(function() return context, function() return active, null, 32, 32, 512);
		var source = new RowSource(), failures = 0, completed = 0;
		var ticket = queue.enqueueKtx2(source, 0, null, function(_) completed++, function(_) failures++);
		active = true; Assert.equals(0, queue.advance()); Assert.equals(0, context.allocations);
		Assert.raises(queue.dispose); active = false;
		queue.advance(); queue.advance(); ticket.cancel();
		Assert.equals(1, source.closed); queue.advance();
		Assert.equals(1, context.cancelled); Assert.equals(0, failures); Assert.equals(0, completed);
		source = new RowSource(); source.failRows = true;
		queue.enqueueKtx2(source, 0, null, function(_) completed++, function(_) failures++);
		queue.advance(); queue.advance();
		Assert.equals(1, failures); Assert.equals(2, context.cancelled); Assert.equals(1, source.closed);
		Assert.equals(0, queue.pendingBytes); queue.dispose();
	}

	public function testPendingAndResidentGenerationChangesNotifyOnce():Void
	{
		var context = new UploadContext(); var queue = new TextureUploadQueue(function() return context, null, null, 32, 32, 512);
		var lost = 0, errors = 0;
		queue.enqueueKtx2(new RowSource(), 0, null, function(_) {}, function(_) errors++, function() lost++);
		queue.advance(); context.generation++; queue.advance(); queue.advance();
		Assert.equals(1, lost); Assert.equals(0, errors); Assert.equals(0, queue.pendingBytes);
		var ticket = queue.enqueueKtx2(new RowSource(), 0, null, function(_) {}, function(_) errors++, function() lost++);
		for (i in 0...6) queue.advance(); Assert.isTrue(ticket.ready);
		context.generation++; queue.advance(); queue.advance();
		Assert.equals(2, lost); Assert.equals(0, queue.residentBytes); queue.dispose();
	}

	public function testOversizedRowsFailWithoutAllocationOrFullPayloadRead():Void
	{
		var context = new UploadContext(); var queue = new TextureUploadQueue(function() return context, null, null, 16, 32, 512);
		var source = new RowSource();
		Assert.raises(function() queue.enqueueKtx2(source, 0, null, function(_) {}, function(_) {}));
		Assert.equals(0, source.payloadBytes); Assert.equals(1, source.closed);
		Assert.equals(0, context.allocations); Assert.equals(0, queue.pendingBytes); queue.dispose();
	}

	public function testLargeSourceNeverReadsOrRetainsAFullDecodedPayload():Void
	{
		var context = new UploadContext();
		var queue = new TextureUploadQueue(function() return context, null, null, 4096, 4096, 16777216);
		var source = new VirtualLargeSource();
		var ticket = queue.enqueueKtx2(source, 0, null, function(_) {}, function(e) throw e);
		checkQueue(queue, ticket);
		Assert.isTrue(ticket.ready); Assert.isNull(ticket.texture.data.pixels);
		Assert.equals(4096, source.largestRead); Assert.equals(4096, queue.peakStagingBytes);
		Assert.equals(1048576, queue.residentBytes); Assert.equals(0, queue.stagingAllocatedBytes);
		Assert.equals(1, source.closed); queue.dispose();
	}

	private function checkQueue(queue:TextureUploadQueue, ticket:gx.textures.TextureUploadQueue.TextureUploadTicket):Void
	{
		for (i in 0...258)
		{
			Assert.isTrue(queue.advance() <= 4096);
			Assert.isTrue(queue.stagingAllocatedBytes <= 4096);
			if (ticket.ready) break;
		}
	}

	public function testStreamPreservesOldDataOnFailureAndReloadsAfterLoss():Void
	{
		var context = new UploadContext(); var queue = new TextureUploadQueue(function() return context, null, null, 32, 32, 1024);
		var backend = new UploadBackend(); var assets = new AssetManager(backend);
		var options = new TextureStreamOptions(0, 0, MANUAL, false); options.uploadQueue = queue;
		var stream = new TextureStream(assets, options);
		var published = stream.addKtx2Level("ship", "ship.ktx2", 0);
		stream.addKtx2Level("ship", "ship.ktx2", 2); stream.request("ship", 2);
		Assert.equals("rgba8-strips", stream.getEntry("ship").loadPath);
		queue.advance(); queue.advance(); Assert.equals(2, published.nativeWidth);
		var old = published.data; context.failUpload = true; stream.request("ship", 0);
		queue.advance(); queue.advance(); Assert.isTrue(published.data == old);
		Assert.equals(0, stream.loadingCount); Assert.equals(8, stream.residentBytes);
		context.failUpload = false; stream.request("ship", 0);
		for (i in 0...7) queue.advance(); Assert.equals(8, published.nativeWidth);
		Assert.equals(128, stream.residentBytes); Assert.isNull(published.data.pixels);
		context.generation++; queue.advance(); // old generation must not remain visible during reload.
		Assert.equals(0, stream.residentCount); Assert.equals(1, stream.loadingCount);
		for (i in 0...7) queue.advance(); Assert.equals(1, stream.residentCount);
		Assert.equals(8, published.nativeWidth); Assert.equals(128, queue.residentBytes);
		stream.dispose(); queue.advance(); Assert.equals(0, queue.residentBytes);
		queue.dispose(); assets.dispose();
	}

	public function testReleaseToZeroCancelsPendingWorkBeforePublishing():Void
	{
		var context = new UploadContext(); var queue = new TextureUploadQueue(function() return context, null, null, 32, 32, 512);
		var assets = new AssetManager(new UploadBackend()); var options = new TextureStreamOptions(); options.uploadQueue = queue;
		var stream = new TextureStream(assets, options); stream.addKtx2Level("ship", "ship.ktx2", 0);
		stream.request("ship"); queue.advance(); stream.release("ship");
		Assert.equals(0, stream.loadingCount); queue.advance();
		Assert.equals(0, stream.residentCount); Assert.equals(0, queue.pendingBytes);
		stream.dispose(); queue.dispose(); assets.dispose();
	}
}

private class UploadContext implements ITextureUploadContext
{
	public var threadViolations:Int = 0;
	#if ((cpp || neko) && !macro)
	var owner = sys.thread.Thread.current();
	#end
	public function checkThread():Void {
		#if ((cpp || neko) && !macro)
		if (sys.thread.Thread.current() != owner) threadViolations++;
		#end
	}
	public var generation:Int = 1;
	public var allocations:Int = 0;
	public var cancelled:Int = 0;
	public var failUpload:Bool = false;
	public var active:Bool = false;
	public var compressedSupport:Bool = true;
	public var submitted:Array<Bytes> = [];
	public function new() {}
	public function isFrameActive():Bool return active;
	public function prepareTextureUploads():Void {}
	public function supportsTextureUpload(spec:TextureUploadSpec):Bool return !spec.isCompressed || compressedSupport;
	public function getTextureGeneration():Int return generation;
	public function beginTextureUpload(spec:TextureUploadSpec):ITextureUploadSession {
		checkThread();
		if (!supportsTextureUpload(spec)) throw "unsupported upload";
		allocations++; return new UploadSession(this, spec);
	}
}
@:access(gx.textures.TextureData)
private class UploadSession implements ITextureUploadSession
{
	var owner:UploadContext; var spec:TextureUploadSpec; var generation:Int; var rows:Int = 0; var closed:Bool = false;
	public var valid(get, never):Bool;
	function get_valid():Bool return !closed && owner.generation == generation;
	public var uploadedRows(get, never):Int;
	function get_uploadedRows():Int return rows;
	public function new(owner:UploadContext, spec:TextureUploadSpec) { this.owner = owner; this.spec = spec; generation = owner.generation; }
	public function uploadRows(bytes:Bytes, offset:Int, count:Int):Void {
		owner.checkThread();
		if (owner.failUpload) throw "upload failure";
		owner.submitted.push(bytes.sub(offset, count * spec.rowBytes)); rows += count;
	}
	public function finish():Texture
	{
		owner.checkThread();
		closed = true; var options = spec.options(); var data = new TextureData(spec.width, spec.height, null, options.premultipliedAlpha, null, options);
		data.uploadOnly = true; data.uploadSpec = spec; return new Texture(data);
	}
	public function cancel():Void { if (!closed) owner.cancelled++; closed = true; }
}
private class RowSource implements IAssetByteSource
{
	var source:BytesAssetSource; var closedFlag:Bool = false;
	public var closed:Int = 0;
	public var payloadBytes:Int = 0;
	public var failRows:Bool = false;
	public var readBytes:Int = 0;
	public var length(get, never):Int;
	function get_length():Int return source.length;
	public var streaming(get, never):Bool;
	function get_streaming():Bool return true;
	public function new(?bytes:Bytes) source = new BytesAssetSource(bytes != null ? bytes : Ktx2Fixture.rgba());
	public function readAt(offset:Int, target:Bytes, targetOffset:Int, count:Int):Void
	{
		if (offset >= 268) { payloadBytes += count; if (failRows) throw "source read failed"; }
		source.readAt(offset, target, targetOffset, count);
		readBytes += count;
	}
	public function close():Void { if (!closedFlag) closed++; closedFlag = true; source.close(); }
}
/** Virtual 512x512 RGBA file. Only the small header exists; payload reads fill caller buffers. */
private class VirtualLargeSource implements IAssetByteSource
{
	var metadata:Bytes;
	public var largestRead:Int = 0;
	public var closed:Int = 0;
	public var length(get, never):Int;
	function get_length():Int return 196 + 1048576;
	public var streaming(get, never):Bool;
	function get_streaming():Bool return true;
	public function new()
	{
		metadata = Ktx2Fixture.rgba(8, 4, 1).sub(0, 196);
		metadata.setInt32(20, 512); metadata.setInt32(24, 512);
		metadata.setInt32(88, 1048576); metadata.setInt32(96, 1048576);
	}
	public function readAt(offset:Int, target:Bytes, targetOffset:Int, count:Int):Void
	{
		if (closed != 0) throw "source closed";
		largestRead = Std.int(Math.max(largestRead, count));
		if (offset < 196) target.blit(targetOffset, metadata, offset, count);
		else target.fill(targetOffset, count, 83);
	}
	public function close():Void { if (closed == 0) closed++; }
}

private class UploadBackend implements IAssetBackend implements IAssetByteSourceBackend
{
	var bytes:Bytes;
	public var opens:Int = 0;
	public var bitmapLoads:Int = 0;
	public var allowBitmap:Bool = false;
	public var deferOpen:Bool = false;
	public var pendingOpen:IAssetByteSource->Void;
	public var openedSources:Array<RowSource> = [];
	public function new(?bytes:Bytes) this.bytes = bytes;
	public function openByteSource(path:String, complete:IAssetByteSource->Void, error:Dynamic->Void):Void {
		opens++; if (deferOpen) pendingOpen = complete;
		else { var source = new RowSource(bytes); openedSources.push(source); complete(source); }
	}
	public function loadBytes(path:String, complete:Bytes->Void, error:Dynamic->Void):Void error("unexpected whole byte load");
	public function loadBitmapData(path:String, complete:BitmapData->Void, error:Dynamic->Void):Void {
		bitmapLoads++; if (allowBitmap) complete(new BitmapData(8, 10)); else error("unexpected bitmap load");
	}
	public function loadTexture(path:String, complete:Texture->Void, error:Dynamic->Void):Void error("unexpected texture load");
	public function loadText(path:String, complete:String->Void, error:Dynamic->Void):Void error("unexpected text load");
	public function loadSound(path:String, complete:ISound->Void, error:Dynamic->Void):Void error("unexpected sound load");
}
