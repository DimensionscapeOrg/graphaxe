package cases.assets;

import gx._internal.lime.assets.LimeAssetBackend;
import gx.assets.AssetCatalog;
import gx.assets.AssetCatalogEntry;
import gx.assets.AssetKind;
import gx.assets.AssetLoadPolicy;
import gx.assets.AssetManager;
import gx.assets.AssetRef;
import gx.assets.PackedTextureVariant;
import gx.assets.PackedTextureVariantFamily;
import haxe.io.Bytes;
import lime.app.Future;
import lime.graphics.Image;
import lime.utils.AssetLibrary;
import lime.utils.AssetType;
import lime.utils.Assets;
import support.ArtBackend;
import support.PictureFixture;
import utest.Assert;
import utest.Test;

/**
 * Whoever is handed an asset may throw. That is told to their `onError`, once, or thrown on when they gave none, as a load
 * operation does. It was taken for a file that failed to load, and lost when nobody listened for one.
 */
class LoadCallbackErrorTest extends Test
{
	var files:ArtBackend;
	var assets:AssetManager;
	var faults:Array<Dynamic>;

	function setup():Void
	{
		files = new ArtBackend();
		files.texts.set("a.txt", "text");
		files.texts.set("a.xml", "<a/>");
		files.texts.set("a.json", "{}");
		files.texts.set("sheet.xml", '<TextureAtlas><SubTexture name="a" x="0" y="0" width="8" height="8"/></TextureAtlas>');
		files.bytes.set("a.bin", Bytes.ofString("bytes"));
		files.bytes.set("a.dds", ArtBackend.dds(16, 16));
		files.pictures.set("a.png", PictureFixture.numbered(16, 16));
		assets = new AssetManager(files);
		faults = [];
	}

	function teardown():Void assets.dispose();

	/** Every named load, listened to or not. */
	public function testNamedLoads():Void
	{
		var mine = function(_:Dynamic):Void throw "mine";
		var loads:Map<String, (Dynamic->Void)->Void> = [
			"text" => fail -> assets.loadText("a", "a.txt", mine, fail),
			"bytes" => fail -> assets.loadBytes("a", "a.bin", mine, fail),
			"xml" => fail -> assets.loadXml("a", "a.xml", mine, fail),
			"json" => fail -> assets.loadJson("a", "a.json", mine, fail),
			"manifest" => fail -> assets.loadManifest("a", "a.json", mine, fail),
			"bitmap data" => fail -> assets.loadBitmapData("a", "a.png", mine, fail),
			"texture" => fail -> assets.loadTexture("a", "a.png", mine, fail),
			"compressed texture" => fail -> assets.loadTexture("a", "a.dds", mine, fail),
			"tileset" => fail -> assets.loadGridTileset("a", "a.png", 8, 8, mine, fail),
			"atlas" => fail -> assets.loadTextureAtlas("a", "a.png", "sheet.xml", mine, fail)
		];
		for (name => load in loads)
		{
			faults = [];
			load(faults.push);
			Assert.same(["mine"], faults, name);
			Assert.equals("mine", thrownBy(() -> load(null)), '$name, with nobody to tell');
		}
	}

	/** What they had asked for did load, and is kept. */
	public function testWhatWasLoadedIsKept():Void
	{
		assets.loadTexture("a", "a.dds", _ -> throw "mine", faults.push);
		Assert.isFalse(assets.getTexture("a").data.disposed);
		assets.loadJson("a", "a.json", _ -> throw "mine", faults.push);
		Assert.notNull(assets.getJson("a"));
	}

	/** A file that isn't what it should be is still told, or nobody is. */
	public function testAFileThatCannotBeRead():Void
	{
		files.texts.set("broken.json", "{");
		assets.loadJson("a", "broken.json", _ -> Assert.fail("there is nothing to hand over"), faults.push);
		Assert.equals(1, faults.length);
		assets.loadJson("a", "broken.json", null);
	}

	/** Two wait for one load: the second is told whatever the first does. */
	public function testOthersWhoWait():Void
	{
		catalog(AssetKind.JSON, "a.json");
		var ref = new AssetRef<Dynamic>(0);
		for (listens in [true, false])
		{
			files.later = true;
			faults = [];
			var told = 0;
			assets.load(ref, _ -> throw "mine", listens ? faults.push : null);
			assets.load(ref, _ -> told++, faults.push);
			var thrown = thrownBy(() -> files.arrive());
			Assert.equals(1, told);
			Assert.same(listens ? ["mine"] : [], faults);
			Assert.equals(listens ? null : "mine", thrown);
			// From the cache it is no different
			files.later = false;
			faults = [];
			thrown = thrownBy(() -> assets.load(ref, _ -> throw "again", listens ? faults.push : null));
			Assert.same(listens ? ["again"] : [], faults);
			Assert.equals(listens ? null : "again", thrown);
			assets.evict(ref);
		}
	}

	/** The next file is for when one can't be loaded, not for when its texture is handed to somebody who throws. */
	public function testNoOtherFileIsTried():Void
	{
		var entry = catalog(AssetKind.TEXTURE, "a.png");
		entry.textureVariants = [new PackedTextureVariant(PackedTextureVariantFamily.RAW, "a.dds")];
		for (policy in [AssetLoadPolicy.DEFAULT, AssetLoadPolicy.BYPASS_CACHE]) for (listens in [true, false])
		{
			faults = [];
			var handed = 0;
			var thrown = thrownBy(() -> assets.load(new AssetRef<Dynamic>(0), _ ->
			{
				handed++;
				throw "mine";
			}, listens ? faults.push : null, policy));
			Assert.equals(1, handed);
			Assert.equals(0, files.textures.length, "the picture was loaded as well");
			Assert.same(listens ? ["mine"] : [], faults);
			Assert.equals(listens ? null : "mine", thrown);
			assets.evict(new AssetRef<Dynamic>(0));
		}
	}

	/** Lime's pictures, which a load of its own decodes. */
	public function testAPictureOfLime():Void
	{
		Assets.registerLibrary("callback-error-test", new PictureLibrary());
		var backend = new LimeAssetBackend();
		Assert.equals("mine", thrownBy(() -> backend.loadTexture("callback-error-test:picture.png", _ -> throw "mine", faults.push)));
		Assert.same([], faults);
		Assets.unloadLibrary("callback-error-test");
	}

	function catalog(kind:AssetKind, path:String):AssetCatalogEntry
	{
		var entry = new AssetCatalogEntry();
		entry.id = entry.residentId = 0;
		entry.kind = kind;
		entry.logicalPath = "a";
		entry.runtimePath = path;
		assets.setCatalog(new AssetCatalog("test", [entry], [], []));
		return entry;
	}

	static function thrownBy(call:Void->Void):Dynamic
	{
		try call() catch (error:Dynamic) return error;
		return null;
	}
}

private class PictureLibrary extends AssetLibrary
{
	override public function exists(id:String, type:String):Bool return id == "picture.png" && type == IMAGE;

	override public function loadImage(id:String):Future<Image> return Future.withValue(new Image(null, 0, 0, 4, 4, 0xFF0000FF));
}
