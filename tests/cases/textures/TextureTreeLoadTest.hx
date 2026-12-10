package cases.textures;

import gx.assets.AssetManager;
import gx.errors.ArgumentError;
import gx.textures.Texture;
import gx.textures.TextureTree;
import gx.textures.TextureTreeOptions;
import gx.textures.TextureTreePage;
import support.ArtBackend;
import support.PageAudit;
import support.PictureFixture;
import utest.Assert;
import utest.Async;
import utest.Test;

/** Pictures a tree fetches by itself: each comes once, whenever it does, and what goes wrong is told and leaves nothing behind. */
class TextureTreeLoadTest extends Test {
	var files:ArtBackend;
	var assets:AssetManager;
	var tree:TextureTree;
	var faults:Array<Dynamic>;
	var pages:Array<TextureTreePage>;
	var textures:Array<Texture>;

	function setup():Void {
		files = new ArtBackend();
		assets = new AssetManager(files);
		tree = new TextureTree(assets, new TextureTreeOptions(32, 32, 1, 1, null, CPU, STANDARD, HYBRID));
		faults = [];
		pages = [];
		textures = [];
		files.pictures.set("small.png", PictureFixture.numbered(8, 6));
		files.pictures.set("page.png", PictureFixture.numbered(32, 32, null, 2));
		files.pictures.set("wide.png", PictureFixture.numbered(40, 8));
		files.bytes.set("page.dds", ArtBackend.dds(32, 32));
		files.bytes.set("bad.dds", haxe.io.Bytes.alloc(30));
		files.texts.set("sheet.xml", '<TextureAtlas><SubTexture name="one" x="0" y="0" width="8" height="8"/><SubTexture name="two" x="8" y="4" width="6" height="10"/></TextureAtlas>');
	}

	function teardown():Void {
		tree.dispose();
		assets.dispose();
	}

	public function testPictures():Void {
		files.later = true;
		tree.loadTexture("a", "small.png", textures.push, faults.push);
		tree.loadTexture("b", "small.png", null, faults.push);
		Assert.equals(0, tree.textureCount);
		files.arrive(true);
		Assert.same(["b", "a"], tree.getEntryIds());
		Assert.equals(tree.getTexture("a"), textures[0]);
		Assert.isNull(PageAudit.check(tree, ["a" => files.pictures["small.png"], "b" => files.pictures["small.png"]], 1));
		files.later = false;
		// Nor is the bitmap they came in kept
		for (bitmap in files.bitmaps) Assert.raises(() -> bitmap.getPixel(0, 0));
		failed(() -> tree.loadTexture("a", "small.png", textures.push, faults.push));
		failed(() -> tree.loadTexture("c", "wide.png", textures.push, faults.push));
		failed(() -> tree.loadTexture("c", "none.png", textures.push, faults.push));
		failed(() -> tree.loadTexture("c", "none.dds", textures.push, faults.push));
		failed(() -> tree.loadTexture("c", "bad.dds", textures.push, faults.push));
		// Compressed pictures aren't packed
		failed(() -> tree.loadTexture("c", "page.dds", textures.push, faults.push));
		tree.loadTexture("c", "none.png", textures.push);
		Assert.equals(1, textures.length);
		for (path in [null, ""]) {
			Assert.raises(() -> tree.loadTexture("c", path, null), ArgumentError);
			Assert.raises(() -> tree.loadTexturePage("c", path, null), ArgumentError);
		}
		Assert.equals(1, tree.pageCount);
	}

	public function testWholePages():Void {
		for (path in ["page.png", "page.dds"]) for (ours in [true, false]) {
			var id = path + ours;
			tree.loadTexturePage(id, path, pages.push, faults.push, id + "!", ours);
			var page = tree.getPage(id), texture = tree.getTexture(id + "!"), data = texture.data;
			Assert.equals(page, pages.pop());
			Assert.isTrue(page.ownsAsset == ours && !page.managed);
			if (path == "page.png") Assert.isNull(PageAudit.wrong(texture, files.pictures["page.png"], 0));
			else Assert.isTrue(data.isCompressed());
			failed(() -> tree.loadTexturePage(id, path, pages.push, faults.push));
			tree.removePage(id);
			Assert.equals(ours, data.disposed);
			texture.dispose();
		}
		failed(() -> tree.loadTexturePage("c", "small.png", pages.push, faults.push));
		failed(() -> tree.loadTexturePage("c", "none.png", pages.push, faults.push));
		failed(() -> tree.loadTexturePage("c", "none.dds", pages.push, faults.push));
		Assert.raises(() -> tree.loadTexturePageToBook("none", "c", "page.png", null), ArgumentError);
		tree.loadTexturePage("c", "page.png", null);
		Assert.same(["c"], tree.getPageIds());
		Assert.isTrue(tree.getPage("c").ownsAsset);
		// All that was made for what couldn't be kept is let go of
		tree.clear();
		for (texture in files.textures) Assert.isTrue(texture.data == null || texture.data.disposed);
	}

	public function testSheets():Void {
		for (path in ["page.png", "page.dds"]) for (backwards in [false, true]) {
			var id = path + backwards, sheet = files.pictures["page.png"];
			files.later = true;
			tree.loadAtlas(id, path, "sheet.xml", pages.push, faults.push, id + ":");
			for (_ in 0...4) files.arrive(backwards);
			files.later = false;
			Assert.equals(0, faults.length, '$faults');
			var page = pages.pop();
			Assert.equals(tree.getPage(id), page);
			Assert.same(["one", "two"], page.getNames());
			Assert.isTrue(page.ownsAsset);
			if (path == "page.png") Assert.isNull(PageAudit.wrong(tree.getTexture(id + ":two"), sheet.cut(8, 4, 6, 10), 0));
			failed(() -> tree.loadAtlas(id, path, "sheet.xml", pages.push, faults.push));
			var data = page.texture.data;
			tree.removePage(id);
			Assert.isTrue(data.disposed);
			failed(() -> tree.loadAtlas(id, path, "none.xml", pages.push, faults.push));
		}
		failed(() -> tree.loadAtlas("c", "none.png", "sheet.xml", pages.push, faults.push));
		failed(() -> tree.loadAtlas("c", "none.dds", "sheet.xml", pages.push, faults.push));
		failed(() -> tree.loadAtlas("c", "small.png", "sheet.xml", pages.push, faults.push));
		Assert.raises(() -> tree.loadAtlasToBook("none", "c", "page.png", "sheet.xml", null), ArgumentError);
		tree.loadAtlas("c", "page.png", "sheet.xml", null, null, null, false);
		Assert.isFalse(tree.getPage("c").ownsAsset);
		Assert.same(["c/one", "c/two"], tree.getEntryIds());
		tree.getPage("c").atlas.dispose();
	}

	/** Of a compressed sheet and its list one may fail before the other has come, which is let go of when it does. */
	public function testHalfOfACompressedSheet():Void {
		for (backwards in [false, true]) for (list in ["none.xml", "broken.xml", "sheet.xml"]) for (sheet in ["page.dds", "bad.dds"]) {
			if (list == "sheet.xml" && sheet == "page.dds") continue;
			var watched = new WatchedTree(assets), about = '$sheet, $list, ${backwards ? "the list first" : "the picture first"}';
			files.texts.set("broken.xml", "<TextureAtlas><SubTexture");
			faults = [];
			files.later = true;
			watched.loadAtlas("c", sheet, list, pages.push, faults.push);
			for (_ in 0...4) files.arrive(backwards);
			files.later = false;
			Assert.equals(1, faults.length, about);
			Assert.equals(0, watched.pageCount + pages.length, about);
			Assert.equals(sheet == "page.dds" ? 1 : 0, watched.arrived.length, about);
			for (texture in watched.arrived) Assert.isTrue(texture.data == null || texture.data.disposed, about);
			watched.dispose();
		}
	}

	/** Nobody has to listen: what goes wrong then leaves things as they were, and no texture behind. For a sheet without its list see `PictureWithoutItsListTest`. */
	public function testNobodyListens():Void {
		var loads:Array<Void->Void> = [
			() -> tree.loadTexture("c", "none.png", null), () -> tree.loadTexture("c", "none.dds", null), () -> tree.loadTexture("c", "wide.png", null),
			() -> tree.loadTexturePage("c", "none.png", null), () -> tree.loadTexturePage("c", "none.dds", null), () -> tree.loadTexturePage("c", "bad.dds", null),
			() -> tree.loadTexturePage("c", "small.png", null), () -> tree.loadAtlas("c", "none.png", "sheet.xml", null),
			() -> tree.loadAtlas("c", "small.png", "sheet.xml", null), () -> tree.loadAtlas("c", "none.dds", "sheet.xml", null), () -> tree.loadAtlas("c", "page.dds", "none.xml", null)
		];
		for (i => load in loads) {
			load();
			Assert.equals(0, tree.pageCount + tree.textureCount, 'load $i');
			for (texture in files.textures) Assert.isTrue(texture.data == null || texture.data.disposed, 'load $i leaves a texture');
		}
	}

	/** Whoever is told of a page may throw: that is told as well, once, and the page stays whole. */
	public function testAListenerThatThrows():Void {
		for (path in ["page.png", "page.dds"]) {
			tree.loadTexturePage(path, path, _ -> throw "whole", faults.push);
			tree.loadAtlas(path + "!", path, "sheet.xml", _ -> throw "sheet", faults.push);
			Assert.same(["whole", "sheet"], faults);
			faults = [];
			for (id in [path, path + "!"]) Assert.isFalse(tree.getPage(id).texture.data.disposed, id);
		}
	}

	/** With nothing to fetch by, compressed pictures are told to have failed, once. */
	public function testNothingToFetchBy():Void {
		var alone = new TextureTree(null, new TextureTreeOptions(32, 32, 1, 1, null, CPU, STANDARD, HYBRID));
		for (load in [() -> alone.loadTexture("c", "none.dds", null, faults.push), () -> alone.loadTexturePage("c", "none.dds", null, faults.push),
			() -> alone.loadAtlas("c", "none.dds", "none.xml", null, faults.push)]) {
			faults = [];
			load();
			Assert.equals(1, faults.length);
			Assert.equals(0, alone.pageCount);
		}
		alone.dispose();
	}

	#if js
	/** Without a store of its own a tree fetches pictures all the same, and tells once of those it can't keep. */
	public function testFetchedWithoutAStore(async:Async):Void {
		var alone = new TextureTree(null, new TextureTreeOptions(32, 32, 1, 1, null, CPU, STANDARD, HYBRID)), told = 0, steps:Array<Void->Void> = [];
		function next():Void steps.shift()();
		function refused(error:Dynamic):Void {
			faults.push(error);
			next();
		}
		steps = [
			() -> alone.loadTexture("a", DOT, _ -> next(), refused),
			() -> alone.loadTexture("a", DOT, _ -> told++, refused),
			() -> alone.loadTexturePage("b", DOT, _ -> told++, refused),
			() -> {
				Assert.equals(2, faults.length);
				Assert.equals(0, told);
				Assert.same(["a"], alone.getEntryIds());
				Assert.equals(1, alone.pageCount);
				Assert.isTrue(alone.getTexture("a").width == 1 && !alone.getTexture("a").data.disposed);
				alone.dispose();
				async.done();
			}
		];
		next();
	}

	/** One pixel. **/
	static final DOT = "data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==";
	#end

	/** Told once, with the tree as it was. **/
	function failed(load:Void->Void, ?pos:haxe.PosInfos):Void {
		var pages = tree.getPageIds(), entries = tree.getEntryIds();
		faults = [];
		load();
		Assert.equals(1, faults.length, pos);
		Assert.same(pages, tree.getPageIds(), pos);
		Assert.same(entries, tree.getEntryIds(), pos);
		faults = [];
	}
}

/** Shows the compressed textures that have come. */
private class WatchedTree extends TextureTree {
	public final arrived:Array<Texture> = [];

	public function new(assets:AssetManager) super(assets, new TextureTreeOptions(32, 32, 1, 1, null, CPU, STANDARD, HYBRID));

	override function loadCompressedTexturePath(path:String, tempName:String, scale:Float, onComplete:Texture->Void, onError:Dynamic->Void):Void
		super.loadCompressedTexturePath(path, tempName, scale, texture -> {
			arrived.push(texture);
			onComplete(texture);
		}, onError);
}
