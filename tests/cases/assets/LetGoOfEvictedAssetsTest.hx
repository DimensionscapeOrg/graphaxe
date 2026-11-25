package cases.assets;

import gx._internal.lime.assets.LimeAssetBackend;
import gx._internal.lime.audio.LimeAudioBackend;
import gx.assets.AssetCatalog;
import gx.assets.AssetCatalogEntry;
import gx.assets.AssetKind;
import gx.assets.AssetManager;
import gx.assets.AssetRef;
import gx.audio._internal.AudioClipData;
import gx.display.BitmapData;
import gx.textures.Texture;
import lime.app.Future;
import lime.graphics.Image;
import lime.media.AudioBuffer;
import lime.utils.AssetLibrary;
import lime.utils.AssetType;
import lime.utils.Assets;
import lime.utils.UInt8Array;
import utest.Assert;
import utest.Test;

/**
	What the asset manager evicts is let go of. Lime keeps what is loaded through it in a cache of its own, which on the web
	kept every picture a game ever loaded.
**/
class LetGoOfEvictedAssetsTest extends Test {
	static inline final LIBRARY = "evicted-assets-test";
	static inline final PICTURE = LIBRARY + ":picture.png";

	var library:CountingLibrary;

	public function setup():Void {
		library = new CountingLibrary();
		Assets.registerLibrary(LIBRARY, library);
	}

	public function teardown():Void Assets.unloadLibrary(LIBRARY);

	public function testAnEvictedPictureIsLoadedAgain():Void {
		Assert.isTrue(Assets.exists(PICTURE, IMAGE));
		var entry = new AssetCatalogEntry();
		entry.id = entry.residentId = 0;
		entry.kind = AssetKind.TEXTURE;
		entry.logicalPath = "picture";
		entry.runtimePath = PICTURE;
		var assets = new AssetManager(new LimeAssetBackend()), ref = new AssetRef<Texture>(0), loaded:Array<Texture> = [];
		assets.setCatalog(new AssetCatalog("test", [entry], [], []));
		for (visit in 1...4) {
			assets.load(ref, loaded.push, fail);
			Assert.equals(visit, loaded.length);
			Assert.equals(visit, library.images);
			// Kept while it is wanted, by the manager and nothing else
			assets.load(ref, texture -> Assert.isTrue(texture == loaded[visit - 1]), fail);
			Assert.equals(visit, library.images);
			Assert.isFalse(Assets.cache.image.exists(PICTURE));
			Assert.isTrue(assets.evict(ref));
		}
		assets.dispose();
	}

	public function testBitmapsLoadedTwiceAreNotOnePicture():Void {
		var backend = new LimeAssetBackend(), loaded:Array<BitmapData> = [];
		for (_ in 0...2) backend.loadBitmapData(PICTURE, loaded.push, fail);
		loaded[0].setPixel32(1, 1, 0xFF00FF00);
		Assert.equals(0xFF00FF00, loaded[0].getPixel32(1, 1));
		Assert.equals(0xFFFF0000, loaded[1].getPixel32(1, 1));
		Assert.isFalse(Assets.cache.image.exists(PICTURE));
	}

	public function testADisposedSoundLetsGoOfItsSamples():Void {
		var buffer = new AudioBuffer();
		buffer.data = new UInt8Array(64);
		// What plays it, which disposing it unloads
		@:privateAccess buffer.__srcHowl = cast {unload: () -> {}};
		Assets.cache.audio.set(LIBRARY + ":sound.ogg", buffer);
		new LimeAudioBackend().disposeClip(new AudioClipData(buffer, 0, 44100, 2, 16, "sound.ogg", false));
		Assert.isNull(buffer.data);
	}

	static function fail(error:Dynamic):Void Assert.fail(Std.string(error));
}

private class CountingLibrary extends AssetLibrary {
	public var images:Int = 0;

	override public function exists(id:String, type:String):Bool return id == "picture.png" && type == IMAGE;

	override public function loadImage(id:String):Future<Image> {
		images++;
		return Future.withValue(new Image(null, 0, 0, 4, 4, 0xFF0000FF));
	}
}
