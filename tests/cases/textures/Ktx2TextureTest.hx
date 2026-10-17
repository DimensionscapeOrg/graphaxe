package cases.textures;

import gx.assets.AssetManager;
import gx.assets.IAssetBackend;
import gx.assets.IAssetByteSource;
import gx.assets.IAssetByteSourceBackend;
import gx.assets.BytesAssetSource;
import gx.audio.ISound;
import gx.display.BitmapData;
import gx.textures.Texture;
import gx.textures.TextureOptions;
import gx.textures.TextureStream;
import gx.textures.TextureStreamOptions;
import haxe.io.Bytes;
import support.Ktx2Fixture;
import utest.Assert;
import utest.Test;

class Ktx2TextureTest extends Test
{
	public function testEagerRawAndCompressedPreserveAlphaAndMips():Void
	{
		var options = new TextureOptions(2, true, true);
		var raw = Texture.fromKtx2Bytes(Ktx2Fixture.rgba(), options);
		Assert.equals(8, raw.nativeWidth); Assert.equals(4, raw.nativeHeight);
		Assert.floatEquals(4, raw.width); Assert.isFalse(raw.data.premultipliedAlpha);
		Assert.isFalse(raw.data.usesMipMapping()); Assert.isTrue(options.premultipliedAlpha);
		Assert.equals(128, raw.data.pixels.length); raw.dispose();
		var bytes = Ktx2Fixture.rgba(8, 4, 4, 145); bytes.set(80 + 96 + 15, 1);
		var bc7 = Texture.fromKtx2Bytes(bytes);
		Assert.isTrue(bc7.data.premultipliedAlpha); Assert.isTrue(bc7.data.usesMipMapping());
		Assert.equals(4, bc7.data.compressed.levels.length);
		Assert.equals(80, bc7.data.compressed.totalBytes); bc7.dispose();
	}

	public function testStreamReadsOneMipAndReleasesAndReloads():Void
	{
		var backend = new RangeBackend(); var assets = new AssetManager(backend);
		var stream = new TextureStream(assets, new TextureStreamOptions(0, 0, MANUAL, false));
		var texture = stream.addKtx2Level("ship", "ship.ktx2", 0);
		Assert.isTrue(texture == stream.addKtx2Level("ship", "ship.ktx2", 2));
		Assert.isTrue(texture == stream.request("ship", 2));
		Assert.equals(1, backend.opened); Assert.equals(1, backend.closed);
		Assert.equals(80 + 96 + 92 + 8, backend.readBytes);
		Assert.equals(2, texture.nativeWidth); Assert.equals(1, texture.nativeHeight);
		Assert.floatEquals(8, texture.width); Assert.floatEquals(4, texture.height);
		Assert.equals(8, stream.residentBytes);
		stream.request("ship", 0);
		Assert.equals(8, texture.nativeWidth); Assert.equals(128, stream.residentBytes);
		Assert.equals(2, backend.closed);
		stream.release("ship"); stream.release("ship"); stream.evict("ship");
		Assert.equals(0, stream.residentBytes);
		stream.request("ship", 2); Assert.equals(3, backend.opened);
		stream.dispose(); assets.dispose(); Assert.equals(3, backend.closed);
	}

	public function testLateSourceAfterRemovalClosesWithoutPublishing():Void
	{
		var backend = new RangeBackend(); backend.defer = true;
		var assets = new AssetManager(backend); var stream = new TextureStream(assets);
		var texture = stream.addKtx2Level("ship", "ship.ktx2", 0);
		stream.request("ship"); stream.remove("ship"); backend.finish();
		Assert.equals(0, stream.residentCount); Assert.equals(0, stream.loadingCount);
		Assert.equals(1, backend.closed);
		Assert.equals(0, backend.readBytes);
		stream.dispose(); assets.dispose();
	}

	public function testBadSourceLeavesPreviousResidentAndCanRetry():Void
	{
		var backend = new RangeBackend(); var assets = new AssetManager(backend);
		var stream = new TextureStream(assets, new TextureStreamOptions(0, 0, MANUAL, false));
		var texture = stream.addKtx2Level("ship", "ship.ktx2", 0);
		stream.addKtx2Level("ship", "ship.ktx2", 2); stream.request("ship", 2);
		var oldData = texture.data;
		backend.corrupt = true; stream.request("ship", 0);
		Assert.isTrue(texture.data == oldData); Assert.equals(0, stream.loadingCount);
		Assert.equals(2, backend.closed); Assert.equals(8, stream.residentBytes);
		backend.corrupt = false; stream.request("ship", 0);
		Assert.isTrue(texture.data != oldData); Assert.equals(8, texture.nativeWidth);
		stream.dispose(); assets.dispose();
	}

	public function testAssetManagerUsesCapabilityWithoutWholeByteCache():Void
	{
		var backend = new RangeBackend(); var assets = new AssetManager(backend);
		var loaded:Texture = null;
		assets.loadTexture("ship", "ship.ktx2", function(t) loaded = t, function(e) throw e);
		Assert.notNull(loaded); Assert.equals(1, backend.opened); Assert.equals(1, backend.closed);
		Assert.equals(0, backend.wholeReads);
		assets.dispose();
	}

	public function testLegacyBackendUsesExplicitWholeByteFallback():Void
	{
		var backend = new LegacyBackend(); var assets = new AssetManager(backend);
		var loaded:Texture = null;
		assets.openByteSource("ship.ktx2", function(source)
		{
			Assert.isFalse(source.streaming); source.close();
		}, function(e) throw e);
		assets.loadTexture("ship", "ship.ktx2", function(t) loaded = t, function(e) throw e);
		Assert.notNull(loaded); Assert.equals(2, backend.wholeReads); assets.dispose();
	}

	public function testDisposeManagerClosesDelayedSource():Void
	{
		var backend = new RangeBackend(); backend.defer = true; var assets = new AssetManager(backend);
		var completed = 0; var failed = 0;
		assets.openByteSource("ship.ktx2", function(source) { completed++; source.close(); }, function(_) failed++);
		assets.dispose(); backend.finish();
		Assert.equals(0, completed); Assert.equals(1, failed); Assert.equals(1, backend.closed);
		Assert.equals(0, backend.readBytes);
	}
}

private class LegacyBackend implements IAssetBackend
{
	public var wholeReads:Int = 0;
	public function new() {}
	public function loadBytes(path:String, complete:Bytes->Void, error:Dynamic->Void):Void { wholeReads++; complete(Ktx2Fixture.rgba()); }
	public function loadBitmapData(path:String, complete:BitmapData->Void, error:Dynamic->Void):Void error("unexpected bitmap load");
	public function loadTexture(path:String, complete:Texture->Void, error:Dynamic->Void):Void error("unexpected texture load");
	public function loadText(path:String, complete:String->Void, error:Dynamic->Void):Void error("unexpected text load");
	public function loadSound(path:String, complete:ISound->Void, error:Dynamic->Void):Void error("unexpected sound load");
}

private class RangeBackend extends LegacyBackend implements IAssetByteSourceBackend
{
	public var opened:Int = 0;
	public var closed:Int = 0;
	public var readBytes:Int = 0;
	public var corrupt:Bool = false;
	public var defer:Bool = false;
	private var pending:IAssetByteSource->Void;
	public function openByteSource(path:String, complete:IAssetByteSource->Void, error:Dynamic->Void):Void
	{
		opened++;
		if (defer) pending = complete; else complete(new TrackedSource(this));
	}
	public function finish():Void { var callback = pending; pending = null; callback(new TrackedSource(this)); }
}

private class TrackedSource implements IAssetByteSource
{
	private var owner:RangeBackend;
	private var source:BytesAssetSource;
	private var closed:Bool = false;
	public var length(get, never):Int;
	private function get_length():Int return source.length;
	public var streaming(get, never):Bool;
	private function get_streaming():Bool return true;
	public function new(owner:RangeBackend)
	{
		this.owner = owner; var bytes = Ktx2Fixture.rgba(); if (owner.corrupt) bytes.set(0, 0);
		source = new BytesAssetSource(bytes);
	}
	public function readAt(offset:Int, destination:Bytes, destinationOffset:Int, count:Int):Void
	{ owner.readBytes += count; source.readAt(offset, destination, destinationOffset, count); }
	public function close():Void { if (!closed) owner.closed++; closed = true; source.close(); }
}
