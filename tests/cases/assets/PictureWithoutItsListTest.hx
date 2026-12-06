package cases.assets;

import gx.assets.AssetCatalog;
import gx.assets.AssetCatalogEntry;
import gx.assets.AssetKind;
import gx.assets.AssetLoadPolicy;
import gx.assets.AssetManager;
import gx.assets.AssetRef;
import gx.textures.TextureTree;
import gx.textures.TextureTreeOptions;
import support.ArtBackend;
import support.PictureFixture;
import utest.Assert;
import utest.Test;

/**
 * A sheet, a bitmap font and a particle effect each come in two files. When the picture arrives and the list of what is on it
 * doesn't, or can't be read, the picture is let go of, and that is told once. It was kept, by a name nobody asks for.
 */
class PictureWithoutItsListTest extends Test {
	static final LISTS = ["none.xml", "broken.xml"];
	static final KINDS = [AssetKind.ATLAS, AssetKind.BITMAP_FONT, AssetKind.PARTICLE_EFFECT];

	var files:ArtBackend;
	var assets:AssetManager;
	var told:Int;
	var made:Int;

	function setup():Void {
		files = new ArtBackend();
		files.pictures.set("page.png", PictureFixture.numbered(32, 32));
		files.texts.set("broken.xml", "<sheet");
		files.later = true;
		assets = new AssetManager(files);
		told = made = 0;
	}

	function teardown():Void assets.dispose();

	public function testASheet():Void each((list, backwards) -> assets.loadTextureAtlas("sheet", "page.png", list, _ -> made++, _ -> told++));

	public function testASheetOfATree():Void {
		var tree = new TextureTree(assets, new TextureTreeOptions(32, 32, 1, 1, null, CPU, STANDARD, HYBRID));
		each((list, backwards) -> tree.loadAtlas("sheet", "page.png", list, _ -> made++, _ -> told++));
		Assert.equals(0, tree.pageCount);
		tree.dispose();
	}

	/** What a catalog lists, kept by the manager or loaded past it. */
	public function testWhatACatalogLists():Void
		for (kind in KINDS) for (policy in [AssetLoadPolicy.DEFAULT, AssetLoadPolicy.BYPASS_CACHE]) each((list, backwards) -> {
			var entry = new AssetCatalogEntry();
			entry.id = entry.residentId = 0;
			entry.kind = kind;
			entry.logicalPath = "sheet";
			entry.texturePath = "page.png";
			entry.xmlPath = list;
			assets.setCatalog(new AssetCatalog("test", [entry], [], []));
			assets.load(new AssetRef<Dynamic>(0), _ -> made++, _ -> told++, policy);
		}, '$kind, $policy, ');

	/** One that is asked for again, now that its list is there, before the first picture arrives. */
	public function testAskedForAgain():Void {
		assets.loadTextureAtlas("sheet", "page.png", "none.xml", _ -> made++, _ -> told++);
		files.texts.set("list.xml", '<TextureAtlas><SubTexture name="a" x="0" y="0" width="8" height="8"/></TextureAtlas>');
		assets.loadTextureAtlas("sheet", "page.png", "list.xml", _ -> made++, _ -> told++);
		for (_ in 0...3) files.arrive(true);
		Assert.equals(1, told);
		Assert.equals(1, made);
		var kept = assets.getTextureAtlas("sheet").texture;
		Assert.isFalse(kept.data.disposed);
		for (texture in files.textures) if (texture != kept) Assert.isTrue(texture.data == null || texture.data.disposed);
	}

	function each(load:(list:String, backwards:Bool) -> Void, said:String = ""):Void
		for (list in LISTS) for (backwards in [false, true]) {
			var which = '$said$list, ${backwards ? "it" : "the picture"} first';
			told = 0;
			load(list, backwards);
			for (_ in 0...3) files.arrive(backwards);
			Assert.equals(1, told, 'told $told times: $which');
			Assert.equals(0, made, which);
			for (texture in files.textures) Assert.isTrue(texture.data == null || texture.data.disposed, 'the picture is still held: $which');
			Assert.same([], assets.getTextureNames("sheet"), which);
			files.textures.resize(0);
		}
}
