package cases.textures;

import gx.assets.AssetManager;
import gx.textures.TextureBook;
import gx.textures.TextureBookOptions;
import gx.textures.TextureTree;
import gx.textures.TextureTreeOptions;
import support.ArtBackend;
import support.PictureFixture;
import utest.Assert;
import utest.Test;

/**
 * Whoever is told of a page or a picture may throw: the page stays whole, and the error is told once, or thrown when they gave
 * nobody to tell. For trees with an `onError` see `TextureTreeLoadTest` too.
 */
class PageListenerErrorTest extends Test
{
	var assets:AssetManager;
	var faults:Array<Dynamic>;

	function setup():Void
	{
		var files = new ArtBackend();
		files.pictures.set("page.png", PictureFixture.numbered(32, 32));
		files.pictures.set("small.png", PictureFixture.numbered(16, 16));
		files.bytes.set("small.dds", ArtBackend.dds(16, 16));
		files.bytes.set("page.dds", ArtBackend.dds(32, 32));
		files.texts.set("sheet.xml", '<TextureAtlas><SubTexture name="one" x="0" y="0" width="8" height="8"/></TextureAtlas>');
		assets = new AssetManager(files);
		faults = [];
	}

	function teardown():Void assets.dispose();

	public function testABook():Void
	{
		for (path in ["page.png", "page.dds"]) for (listens in [true, false])
		{
			var book = new TextureBook(assets, new TextureBookOptions(32));
			faults = [];
			var thrown = thrownBy(() -> book.loadTexturePage("a", path, _ -> throw "mine", listens ? faults.push : null));
			told(listens, thrown, path);
			var texture = book.getPage("a").texture;
			Assert.isTrue(texture.data != null && !texture.data.disposed, '$path: the page has lost its texture');
			book.dispose();
		}
	}

	public function testATree():Void
	{
		for (path in ["page.png", "page.dds"]) for (listens in [true, false])
		{
			var tree = new TextureTree(assets, new TextureTreeOptions(32, 32, 1, 1, null, CPU, STANDARD, HYBRID, true));
			var fail = listens ? error -> faults.push(error) : null;
			for (load in [
				() -> tree.loadTexture("a", StringTools.replace(path, "page", "small"), _ -> throw "mine", fail),
				() -> tree.loadTexturePage("b", path, _ -> throw "mine", fail),
				() -> tree.loadAtlas("c", path, "sheet.xml", _ -> throw "mine", fail)
			])
			{
				faults = [];
				told(listens, thrownBy(load), path);
			}
			for (id in tree.getEntryIds()) Assert.isFalse(tree.getTexture(id).data.disposed, '$path: $id');
			Assert.isFalse(tree.getPage("b").texture.data.disposed, path);
			Assert.isFalse(tree.getPage("c").texture.data.disposed, path);
			tree.dispose();
		}
	}

	function told(listens:Bool, thrown:Dynamic, about:String):Void
	{
		Assert.same(listens ? ["mine"] : [], faults, about);
		Assert.equals(listens ? null : "mine", thrown, '$about, ${listens ? "with" : "without"} an onError');
	}

	static function thrownBy(call:Void->Void):Dynamic
	{
		try call() catch (error:Dynamic) return error;
		return null;
	}
}
