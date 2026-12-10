package cases.textures;

import gx.assets.AssetManager;
import gx.events.TextureTreeEvent;
import gx.math.Rectangle;
import gx.textures.DynamicTextureAtlas;
import gx.textures.DynamicTextureAtlasOptions;
import gx.textures.RenderTexture;
import gx.textures.Texture;
import gx.textures.TextureAtlas;
import gx.textures.TextureOptions;
import gx.textures.TextureTree;
import gx.textures.TextureTreeOptions;
import support.ArtBackend;
import support.PictureFixture;
import utest.Assert;
import utest.Test;

/** A page that is refused because the name of something on it is taken leaves the tree as it was. */
class PageRefusedTest extends Test {
	public function testAPictureOfThatNameIsThere():Void check(tree -> tree.addTexturePage("page", PictureFixture.numbered(32, 32).texture(), "taken"));

	public function testASheetWithThatName():Void check(tree -> {
		var sheet = new TextureAtlas(PictureFixture.numbered(32, 32).texture());
		for (name in ["first", "taken"]) sheet.addRegion(name, new Rectangle(0, 0, 8, 8));
		tree.addAtlas("page", sheet, "");
	});

	/** One that was fetched is let go of, so a page that stayed would have no picture. */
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

	/** Nor is there a page for a picture that can't be packed, or room taken on one: compressed, of another scale, or with nothing to read. */
	public function testAPictureThatCannotBePacked():Void {
		for (what in ["compressed", "another scale", "nothing to read"]) {
			var texture = switch (what) {
				case "compressed": Texture.fromCompressedBytes(ArtBackend.dds(8, 8), "a.dds", new TextureOptions(1, false, false));
				case "another scale": Texture.fromPixels(8, 8, haxe.io.Bytes.alloc(256), new TextureOptions(2, false, false));
				default: new RenderTexture(null, 8, 8);
			}
			var tree = new TextureTree(null, new TextureTreeOptions(32, 32, 1, 1, null, CPU, STANDARD, HYBRID)), told = [];
			tree.addEventListener(TextureTreeEvent.CHANGE, (event:TextureTreeEvent) -> told.push(event.changeType));
			Assert.isTrue(refuses(() -> tree.addTexture("a", texture)), what);
			Assert.equals(0, tree.pageCount, what);
			Assert.equals(0, told.length, what);
			tree.addTexture("b", PictureFixture.numbered(8, 8).texture());
			Assert.equals(1, tree.pageCount, what);
			Assert.isTrue(refuses(() -> tree.addTexture("a", texture)), what);
			Assert.same(["b"], tree.getEntryIds(), what);
			Assert.equals(1, tree.pageCount, what);
			tree.dispose();
			var atlas = new DynamicTextureAtlas(null, new DynamicTextureAtlasOptions(32, 32, 1, 1, CPU));
			Assert.isTrue(refuses(() -> atlas.addTexture("a", texture)), what);
			Assert.equals(0.0, atlas.occupancy, what);
			atlas.dispose();
			texture.dispose();
		}
	}

	static function refuses(add:Void->Void):Bool {
		try add() catch (_:Dynamic) return true;
		return false;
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
