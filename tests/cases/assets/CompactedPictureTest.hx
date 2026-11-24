package cases.assets;

import gx.assets.AssetBundleRef;
import gx.assets.AssetCatalog;
import gx.assets.AssetCatalogBundle;
import gx.assets.AssetCatalogEntry;
import gx.assets.AssetKind;
import gx.assets.AssetLoadPolicy;
import gx.assets.AssetManager;
import gx.assets.AssetRef;
import gx.assets.IAssetBackend;
import gx.audio.ISound;
import gx.display.BitmapData;
import gx.math.Rectangle;
import gx.textures.Texture;
import haxe.io.Bytes;
import support.PictureFixture;
import utest.Assert;
import utest.Test;

/** Pictures the build cropped or keeps as mirror images (`AssetRule.compacted`): sub-textures of a texture, not of an atlas. */
class CompactedPictureTest extends Test {
	var backend:PictureBackend;
	var assets:AssetManager;

	public function setup():Void {
		backend = new PictureBackend();
		assets = new AssetManager(backend);
		var file = entry(0, "art/a.png", AssetKind.TEXTURE, 0);
		var west = entry(1, "art/west", AssetKind.SUB_TEXTURE, 0), east = entry(2, "art/east", AssetKind.SUB_TEXTURE, 0);
		west.frame = new Rectangle(-2, -1, 10, 8);
		east.frame = new Rectangle(-3, -1, 10, 8);
		east.flipX = true;
		var bundle = new AssetCatalogBundle();
		bundle.id = 0;
		bundle.name = "art";
		bundle.entryIds = [1, 2];
		assets.setCatalog(new AssetCatalog("test", [file, west, east], [], [bundle]));
	}

	public function teardown():Void assets.dispose();

	public function testPicturesThatShareAFileLoadItOnceAndEachIsItself():Void {
		Assert.isNull(assets.get(new AssetRef<Texture>(1)));
		var loaded:Array<Texture> = [];
		assets.load(new AssetRef<Texture>(1), loaded.push, fail);
		assets.load(new AssetRef<Texture>(2), loaded.push, fail);
		Assert.same(["art/a.png"], backend.loads);
		var west = loaded[0], east = loaded[1];
		Assert.isTrue(west.data == east.data);
		Assert.equals(10.0, west.width);
		Assert.equals(5.0, west.region.width);
		Assert.equals(-2.0, west.frameX);
		Assert.equals(-3.0, east.frameX);
		Assert.isTrue(east.flipX && !west.flipX && !east.flipY);
		Assert.isTrue(assets.get(new AssetRef<Texture>(2)).flipX);
		Assert.isTrue(assets.getTexture("art/east").flipX);
		// They are views: letting go of one leaves the other
		east.dispose();
		Assert.isFalse(west.data.disposed);
	}

	public function testABundleLoadsPinsAndReleasesTheFile():Void {
		var art = new AssetBundleRef(0), ready = false;
		assets.prepare(art, (_, _, _) -> {}, () -> ready = true, fail);
		Assert.isTrue(ready);
		Assert.same(["art/a.png"], backend.loads);
		var data = assets.get(new AssetRef<Texture>(1)).data;
		assets.pin(art);
		Assert.isFalse(assets.evict(new AssetRef<Texture>(2)));
		assets.release(art);
		Assert.isTrue(assets.evict(new AssetRef<Texture>(2)));
		Assert.isTrue(data.disposed);
		Assert.isNull(assets.get(new AssetRef<Texture>(1)));
	}

	public function testOneLoadedPastTheCacheIsItsOwn():Void {
		var own:Texture = null;
		assets.load(new AssetRef<Texture>(2), texture -> own = texture, fail, AssetLoadPolicy.BYPASS_CACHE);
		Assert.isTrue(own.flipX);
		Assert.equals(10.0, own.width);
		Assert.isNull(assets.get(new AssetRef<Texture>(2)));
		var data = own.data;
		own.dispose();
		Assert.isTrue(data.disposed);
	}

	static function entry(id:Int, path:String, kind:AssetKind, resident:Int):AssetCatalogEntry {
		var entry = new AssetCatalogEntry();
		entry.id = id;
		entry.logicalPath = path;
		entry.runtimePath = "art/a.png";
		entry.kind = kind;
		entry.residentId = resident;
		return entry;
	}

	static function fail(error:Dynamic):Void Assert.fail(Std.string(error));
}

private class PictureBackend implements IAssetBackend {
	public var loads:Array<String> = [];

	public function new() {}

	public function loadTexture(path:String, onComplete:Texture->Void, onError:Dynamic->Void):Void {
		loads.push(path);
		onComplete(PictureFixture.numbered(5, 6).texture());
	}

	public function loadBitmapData(path:String, onComplete:BitmapData->Void, onError:Dynamic->Void):Void onError("unexpected bitmap");

	public function loadBytes(path:String, onComplete:Bytes->Void, onError:Dynamic->Void):Void onError("unexpected bytes");

	public function loadText(path:String, onComplete:String->Void, onError:Dynamic->Void):Void onError("unexpected text");

	public function loadSound(path:String, onComplete:ISound->Void, onError:Dynamic->Void):Void onError("unexpected sound");
}
