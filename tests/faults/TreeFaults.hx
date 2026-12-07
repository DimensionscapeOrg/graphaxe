package faults;

import gx.assets.AssetManager;
import gx.math.Rectangle;
import gx.textures.TextureAtlas;
import gx.textures.TextureTree;
import gx.textures.TextureTreeOptions;
import support.ArtBackend;
import support.PictureFixture;
import utest.Assert;
import utest.Test;

/** A page that is refused because the name of something on it is taken should leave the tree as it was, and stays in it instead. */
class TreeFaults extends Test {
	public function testAPictureOfThatNameIsThere():Void check(tree -> tree.addTexturePage("page", PictureFixture.numbered(32, 32).texture(), "taken"));

	public function testASheetWithThatName():Void check(tree -> {
		var sheet = new TextureAtlas(PictureFixture.numbered(32, 32).texture());
		for (name in ["first", "taken"]) sheet.addRegion(name, new Rectangle(0, 0, 8, 8));
		tree.addAtlas("page", sheet, "");
	});

	/** One that was fetched is let go of, so the page that stays has no picture. */
	public function testAFetchedOne():Void {
		var files = new ArtBackend(), assets = new AssetManager(files);
		files.pictures.set("page.png", PictureFixture.numbered(32, 32));
		var tree = new TextureTree(assets, new TextureTreeOptions(32, 32, 1, 1, null, CPU, STANDARD, HYBRID)), told = 0;
		tree.addTexture("taken", PictureFixture.numbered(8, 8).texture());
		tree.loadTexturePage("page", "page.png", _ -> Assert.fail("It is told to be there"), _ -> told++, "taken");
		Assert.equals(1, told);
		var page = tree.getPage("page");
		Assert.isTrue(page == null || page.texture.data != null, "The page has no picture");
		Assert.isNull(page);
		tree.dispose();
		assets.dispose();
	}

	function check(add:TextureTree->Void):Void {
		var tree = new TextureTree(null, new TextureTreeOptions(32, 32, 1, 1, null, CPU, STANDARD, HYBRID)), one = tree.addTexture("taken", PictureFixture.numbered(8, 8).texture());
		var refused = false;
		try add(tree) catch (error:gx.errors.ArgumentError) refused = true;
		Assert.isTrue(refused);
		Assert.isFalse(tree.hasPage("page"));
		Assert.same(["taken"], tree.getEntryIds());
		Assert.equals(1, tree.pageCount);
		Assert.equals(one, tree.getTexture("taken"));
		tree.dispose();
	}
}
