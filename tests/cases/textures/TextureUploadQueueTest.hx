package cases.textures;

import gx.assets.IAssetByteSource;
import gx.assets.BytesAssetSource;
import gx.assets.AssetManager;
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
	public var generation:Int = 1;
	public var allocations:Int = 0;
	public var cancelled:Int = 0;
	public var failUpload:Bool = false;
	public var active:Bool = false;
	public function new() {}
	public function isFrameActive():Bool return active;
	public function getTextureGeneration():Int return generation;
	public function beginTextureUpload(spec:TextureUploadSpec):ITextureUploadSession { allocations++; return new UploadSession(this, spec); }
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
	public function uploadRows(bytes:Bytes, offset:Int, count:Int):Void { if (owner.failUpload) throw "upload failure"; rows += count; }
	public function finish():Texture
	{
		closed = true; var options = spec.options(); var data = new TextureData(spec.width, spec.height, null, options.premultipliedAlpha, null, options);
		data.uploadOnly = true; return new Texture(data);
	}
	public function cancel():Void { if (!closed) owner.cancelled++; closed = true; }
}
private class RowSource implements IAssetByteSource
{
	var source:BytesAssetSource; var closedFlag:Bool = false;
	public var closed:Int = 0;
	public var payloadBytes:Int = 0;
	public var failRows:Bool = false;
	public var length(get, never):Int;
	function get_length():Int return source.length;
	public var streaming(get, never):Bool;
	function get_streaming():Bool return true;
	public function new() source = new BytesAssetSource(Ktx2Fixture.rgba());
	public function readAt(offset:Int, target:Bytes, targetOffset:Int, count:Int):Void
	{
		if (offset >= 268) { payloadBytes += count; if (failRows) throw "source read failed"; }
		source.readAt(offset, target, targetOffset, count);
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
	public function new() {}
	public function openByteSource(path:String, complete:IAssetByteSource->Void, error:Dynamic->Void):Void complete(new RowSource());
	public function loadBytes(path:String, complete:Bytes->Void, error:Dynamic->Void):Void error("unexpected whole byte load");
	public function loadBitmapData(path:String, complete:BitmapData->Void, error:Dynamic->Void):Void error("unexpected bitmap load");
	public function loadTexture(path:String, complete:Texture->Void, error:Dynamic->Void):Void error("unexpected texture load");
	public function loadText(path:String, complete:String->Void, error:Dynamic->Void):Void error("unexpected text load");
	public function loadSound(path:String, complete:ISound->Void, error:Dynamic->Void):Void error("unexpected sound load");
}
