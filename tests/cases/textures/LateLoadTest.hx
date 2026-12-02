package cases.textures;

import gx.assets.AssetManager;
import gx.assets.IAssetBackend;
import gx.audio.ISound;
import gx.display.BitmapData;
import gx.textures.Bc7Encoder;
import gx.textures.Texture;
import gx.textures.TextureBook;
import gx.textures.TextureBookOptions;
import gx.textures.TextureStream;
import gx.textures.TextureTree;
import gx.textures.TextureTreeOptions;
import haxe.io.Bytes;
import support.PictureFixture;
import utest.Assert;
import utest.Test;

/** What arrives after whoever asked for it was disposed is let go of and told as a failure, where it threw out of the loader. */
class LateLoadTest extends Test {
	var files:LateFiles;
	var assets:AssetManager;
	var faults:Array<Dynamic>;
	var arrived:Int;

	function setup():Void {
		files = new LateFiles();
		assets = new AssetManager(files);
		faults = [];
		arrived = 0;
	}

	function teardown():Void assets.dispose();

	public function testATree():Void {
		var tree = new TextureTree(assets, new TextureTreeOptions(16, 16));
		tree.loadTexture("a", "a.png", _ -> arrived++, faults.push);
		tree.loadTexture("b", "b.dds", _ -> arrived++, faults.push);
		tree.loadTexturePage("c", "c.png", _ -> arrived++, faults.push);
		tree.loadTexturePage("d", "d.dds", _ -> arrived++, faults.push);
		tree.loadAtlas("e", "e.png", "e.xml", _ -> arrived++, faults.push);
		// In two files, one of which is there first, and told once
		tree.loadAtlas("f", "f.dds", "f.xml", _ -> arrived++, faults.push);
		tree.dispose();
		allLetGo(6);
	}

	public function testABook():Void {
		var book = new TextureBook(assets, new TextureBookOptions(16));
		book.loadTexture("a", "a.png", _ -> arrived++, faults.push);
		book.loadTexturePage("b", "b.dds", _ -> arrived++, faults.push);
		book.dispose();
		allLetGo(2);
	}

	/** Nobody asked a stream to tell: it only has to let go. */
	public function testAStream():Void {
		var stream = new TextureStream(assets);
		for (path in ["a.png", "b.dds"]) {
			stream.addPath(path, path, 0, 16, 16);
			stream.request(path);
		}
		stream.dispose();
		allLetGo(0);
	}

	/** One of the two files of a sheet isn't there: that is told once, whichever comes first, and the picture isn't kept. */
	public function testASheetWithoutItsList():Void {
		for (backwards in [false, true]) {
			var tree = new TextureTree(assets, new TextureTreeOptions(16, 16));
			faults = [];
			tree.loadAtlas("a", "a.dds", "missing.xml", _ -> arrived++, faults.push);
			files.arrive(backwards);
			Assert.equals(1, faults.length);
			tree.loadAtlas("a", "missing.dds", "missing.xml", _ -> arrived++, faults.push);
			files.arrive(backwards);
			Assert.equals(2, faults.length);
			Assert.equals(0, arrived);
			Assert.equals(0, tree.pageCount);
			tree.dispose();
		}
	}

	function allLetGo(told:Int):Void {
		while (files.waiting.length > 0) files.arrive();
		Assert.equals(told, faults.length, '$faults');
		Assert.equals(0, arrived);
		for (texture in files.textures) Assert.isTrue(texture.data == null || texture.data.disposed);
	}
}

/** Files that arrive when they are told to. **/
private class LateFiles implements IAssetBackend {
	public var waiting:Array<Void->Void> = [];
	public final textures:Array<Texture> = [];

	public function new() {}

	public function arrive(backwards:Bool = false):Void {
		var ready = waiting;
		waiting = [];
		if (backwards) ready.reverse();
		for (give in ready) give();
	}

	public function loadTexture(path:String, onComplete:Texture->Void, onError:Dynamic->Void):Void later(path, () -> {
		var texture = PictureFixture.numbered(16, 16).texture();
		textures.push(texture);
		onComplete(texture);
	}, onError);

	public function loadBitmapData(path:String, onComplete:BitmapData->Void, onError:Dynamic->Void):Void
		later(path, () -> onComplete(new BitmapData(8, 8, true, 0xFF336699)), onError);

	public function loadBytes(path:String, onComplete:Bytes->Void, onError:Dynamic->Void):Void
		later(path, () -> onComplete(Bc7Encoder.encodeDds(PictureFixture.numbered(16, 16).pixels, 16, 16)), onError);

	public function loadText(path:String, onComplete:String->Void, onError:Dynamic->Void):Void
		later(path, () -> onComplete('<TextureAtlas><SubTexture name="one" x="0" y="0" width="8" height="8"/></TextureAtlas>'), onError);

	public function loadSound(path:String, onComplete:ISound->Void, onError:Dynamic->Void):Void onError("no sounds here");

	function later(path:String, give:Void->Void, onError:Dynamic->Void):Void
		waiting.push(() -> if (path.indexOf("missing") == 0) onError('no file $path') else give());
}
