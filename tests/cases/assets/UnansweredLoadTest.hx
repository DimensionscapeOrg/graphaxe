package cases.assets;

import gx.assets.AssetCatalog;
import gx.assets.AssetCatalogEntry;
import gx.assets.AssetKind;
import gx.assets.AssetLoadPolicy;
import gx.assets.AssetManager;
import gx.assets.AssetRef;
import gx.assets._internal.AssetTextureLease;
import gx.display.BitmapData;
import gx.textures.Texture;
import haxe.io.Bytes;
import support.ArtBackend;
import support.PictureFixture;
import utest.Assert;
import utest.Test;

/**
 * Whoever asks for an asset is always answered. One that couldn't be asked for at all, before there was a backend, kept
 * every later load of it waiting, and what arrived once the manager was disposed was kept by nobody and told to nobody.
 */
@:access(gx.assets.AssetManager)
class UnansweredLoadTest extends Test
{
	static final KINDS = [
		AssetKind.TEXT => "a.txt", AssetKind.BYTES => "a.bin", AssetKind.XML => "a.xml", AssetKind.JSON => "a.json", AssetKind.MANIFEST => "a.json",
		AssetKind.BITMAP_DATA => "a.png", AssetKind.TEXTURE => "a.png", AssetKind.ATLAS => "a.png"
	];

	var files:ArtBackend;
	var assets:AssetManager;
	var arrived:Int;
	var faults:Array<Dynamic>;

	function setup():Void
	{
		files = new ArtBackend();
		files.texts.set("a.txt", "text");
		files.texts.set("a.xml", '<TextureAtlas><SubTexture name="a" x="0" y="0" width="8" height="8"/></TextureAtlas>');
		files.texts.set("a.json", "{}");
		files.bytes.set("a.bin", Bytes.ofString("bytes"));
		files.bytes.set("a.dds", ArtBackend.dds(16, 16));
		files.pictures.set("a.png", PictureFixture.numbered(16, 16));
		arrived = 0;
		faults = [];
	}

	function teardown():Void if (assets != null) assets.dispose();

	public function testAskedForBeforeThereIsABackend():Void
	{
		for (kind => path in KINDS)
		{
			assets = new AssetManager();
			var ref = catalog(kind, path);
			Assert.raises(() -> assets.load(ref, _ -> arrived++, faults.push), gx.errors.AssetError);
			assets.setBackend(files);
			arrived = 0;
			assets.load(ref, _ -> arrived++, faults.push);
			Assert.equals(1, arrived, '$kind');
			assets.dispose();
		}
		Assert.same([], faults);
	}

	/** A texture somebody streams is loaded for all of them at once. */
	public function testATextureThatIsSharedBeforeThereIsABackend():Void
	{
		assets = new AssetManager();
		var ref = catalog(AssetKind.TEXTURE, "a.png");
		var lease = assets.leaseTexture(cast ref, null, null);
		lease.failed = faults.push;
		lease.start();
		assets.load(ref, _ -> arrived++, faults.push);
		Assert.equals(2 + 1, faults.length, "each is told, the lease of both tries");
		assets.setBackend(files);
		assets.load(ref, _ -> arrived++, faults.push);
		Assert.equals(1, arrived);
		lease.release();
	}

	public function testWhatArrivesOnceDisposedIsLetGoOf():Void
	{
		files.later = true;
		for (kind => path in KINDS)
		{
			assets = new AssetManager(files);
			var ref = catalog(kind, path);
			// Two who wait for the same
			for (_ in 0...2) assets.load(ref, _ -> arrived++, faults.push);
			assets.dispose();
			letGo(2, '$kind');
		}
	}

	/** Loaded past the cache it is theirs, not the manager's. */
	public function testWhatIsNotKeptStillArrives():Void
	{
		files.later = true;
		assets = new AssetManager(files);
		var ref = catalog(AssetKind.TEXTURE, "a.png"), texture:Texture = null;
		assets.load(ref, value -> texture = cast value, faults.push, AssetLoadPolicy.BYPASS_CACHE);
		assets.dispose();
		files.arrive();
		Assert.same([], faults);
		Assert.isFalse(texture.data.disposed);
		texture.dispose();
	}

	public function testNamedLoadsThatArriveOnceDisposed():Void
	{
		files.later = true;
		assets = new AssetManager(files);
		assets.loadText("a", "a.txt", _ -> arrived++, faults.push);
		assets.loadBitmapData("a", "a.png", _ -> arrived++, faults.push);
		assets.loadTexture("a", "a.png", _ -> arrived++, faults.push);
		assets.loadTexture("b", "a.dds", _ -> arrived++, faults.push);
		assets.loadTexture("c", "a.png", _ -> arrived++, faults.push, "family");
		assets.loadGridTileset("a", "a.png", 8, 8, _ -> arrived++, faults.push);
		assets.loadTextureAtlas("a", "a.png", "a.xml", _ -> arrived++, faults.push);
		assets.dispose();
		letGo(7, "named");
		Assert.isNull(assets.getTextureArrayFamily("family"));
	}

	/** Not what it was asked for by: a manager can be given a catalog again, and what is asked for then arrives. */
	public function testUsedAgain():Void
	{
		files.later = true;
		assets = new AssetManager(files);
		var ref = catalog(AssetKind.TEXTURE, "a.png");
		assets.load(ref, _ -> arrived++, faults.push);
		assets.dispose();
		catalog(AssetKind.TEXTURE, "a.png");
		var again:Texture = null;
		assets.load(ref, texture -> again = cast texture, faults.push);
		files.arrive();
		Assert.equals(0, arrived);
		Assert.equals(1, faults.length);
		Assert.isTrue(files.textures[1] == again);
		Assert.isTrue(files.textures[0].data == null || files.textures[0].data.disposed);
		Assert.isFalse(again.data.disposed);
	}

	/** One waits for a texture that is being streamed: with the manager goes the stream, and nothing arrives any more. */
	public function testATextureThatIsShared():Void
	{
		files.later = true;
		assets = new AssetManager(files);
		var ref = catalog(AssetKind.TEXTURE, "a.png");
		assets.leaseTexture(cast ref, null, null).start();
		assets.load(ref, _ -> arrived++, faults.push);
		assets.dispose();
		letGo(1, "shared");
	}

	function letGo(told:Int, about:String):Void
	{
		for (_ in 0...3) files.arrive();
		Assert.equals(0, arrived, about);
		Assert.equals(told, faults.length, '$about: $faults');
		for (texture in files.textures) Assert.isTrue(texture.data == null || texture.data.disposed, '$about: a texture is still held');
		for (bitmap in files.bitmaps) Assert.isTrue(@:privateAccess bitmap.image == null, '$about: a picture is still held');
		Assert.same([], assets.getTextureNames(), about);
		files.textures.resize(0);
		files.bitmaps.resize(0);
		arrived = 0;
		faults = [];
	}

	function catalog(kind:AssetKind, path:String):AssetRef<Dynamic>
	{
		var entry = new AssetCatalogEntry();
		entry.id = entry.residentId = 0;
		entry.kind = kind;
		entry.logicalPath = "a";
		entry.runtimePath = entry.texturePath = path;
		entry.xmlPath = "a.xml";
		assets.setCatalog(new AssetCatalog("test", [entry], [], []));
		return new AssetRef<Dynamic>(0);
	}
}
