package cases.textures;

import gx.assets.AssetManager;
import gx.errors.ArgumentError;
import gx.errors.StateError;
import gx.events.TextureBookEvent;
import gx.textures.Texture;
import gx.textures.TextureBook;
import gx.textures.TextureBookOptions;
import gx.textures.TextureBookPage;
import gx.textures.TextureOptions;
import support.ArtBackend;
import support.GlRig;
import support.PageAudit;
import support.PictureFixture;
import utest.Assert;
import utest.Test;

/** Whole textures of one size, kept by name and number. */
class TextureBookTest extends Test {
	var book:TextureBook;
	var files:ArtBackend;
	var made:Array<Texture>;

	function setup():Void {
		files = new ArtBackend();
		made = [];
		book = new TextureBook(new AssetManager(files), new TextureBookOptions(8, 6));
	}

	function teardown():Void {
		book.dispose();
		for (texture in made) texture.dispose();
	}

	public function testPagesAreFoundByNameAndNumber():Void {
		Assert.equals(0, book.pageCount + book.textureCount);
		Assert.isFalse(book.advancedSupported);
		Assert.isNull(book.family);
		var a = picture(1), b = picture(2), c = picture(3);
		Assert.equals(a, book.addTexture("a", a));
		var second = book.addTexturePage("b", b, "bee");
		Assert.equals(c, book.addTexture("c", c));
		Assert.equals(3, book.pageCount);
		Assert.equals(3, book.textureCount);
		Assert.same(["a", "b", "c"], book.getPageIds());
		Assert.same(["a", "bee", "c"], book.getEntryIds());
		Assert.equals("bee", second.entryId);
		Assert.isFalse(second.ownsAsset);
		for (i in 0...3) numbered(i);
		Assert.equals(b, book.getTexture("bee"));
		Assert.isNull(book.getTexture("b"));
		Assert.isTrue(book.hasPage("b") && book.hasTexture("bee") && !book.hasPage("bee") && !book.hasTexture("b") && !book.hasPage(null) && !book.hasTexture(null));
		Assert.isNull(book.getTexture(null));
		Assert.isNull(book.getEntry(null));
		Assert.isNull(book.getPage(null));
		Assert.equals(-1, book.getPageIndex(null));
		Assert.equals(-1, book.getPageIndex("bee"));
		Assert.equals(-1, book.getEntryIndex(null));
		Assert.equals(-1, book.getEntryIndex("b"));
		for (i in [-1, 3]) {
			Assert.isNull(book.getPageIdAt(i));
			Assert.isNull(book.getEntryIdAt(i));
			Assert.isNull(book.getPageAt(i));
			Assert.isNull(book.getEntryAt(i));
		}
		book.getPageIds().pop();
		book.getEntryIds().pop();
		Assert.equals(3, book.getPageIds().length);
		Assert.equals(3, book.getEntryIds().length);

		var entry = second.entry;
		book.removePage("b");
		book.removePage("b");
		Assert.isFalse(second.active || entry.available);
		Assert.isNull(second.getTexture());
		Assert.isNull(entry.texture);
		Assert.isNull(entry.pageId);
		Assert.isNull(second.entryId);
		Assert.same([-1, -1, -1], [second.index, second.layer, entry.index]);
		Assert.isFalse(b.data.disposed);
		Assert.same(["a", "c"], book.getPageIds());
		Assert.same(["a", "c"], book.getEntryIds());
		for (i in 0...2) numbered(i);
		// The names are free again
		book.addTexturePage("bee", b, "b");
		numbered(2);
	}

	function numbered(i:Int, ?pos:haxe.PosInfos):Void {
		var page = book.getPageAt(i), entry = book.getEntryAt(i);
		Assert.isTrue(page.index == i && entry.index == i && page.entry == entry && entry.page == page && page.book == book && entry.book == book && page.active
			&& entry.available, 'number $i', pos);
		Assert.isTrue(page.id == book.getPageIdAt(i) && entry.id == book.getEntryIdAt(i) && page.texture == entry.texture && page.getTexture() == page.texture
			&& entry.pageId == page.id && page.layer == -1, 'number $i', pos);
		Assert.isTrue(book.getPage(page.id) == page && book.getEntry(entry.id) == entry && book.getPageIndex(page.id) == i && book.getEntryIndex(entry.id) == i, 'number $i', pos);
	}

	public function testPagesThatCannotBeTaken():Void {
		book.addTexturePage("p", picture(1), "e");
		var content = book.contentRevision, news = 0;
		book.addEventListener(TextureBookEvent.CHANGE, _ -> news++);
		refused(() -> book.addTexturePage("x", null));
		for (name in [null, "", "p"]) refused(() -> book.addTexturePage(name, picture(2), "x"));
		for (name in ["", "e"]) refused(() -> book.addTexturePage("x", picture(2), name));
		refused(() -> book.addTexture("x", texture(PictureFixture.numbered(7, 6))));
		refused(() -> book.addTexture("x", texture(PictureFixture.numbered(8, 5))));
		refused(() -> book.addTexture("x", texture(PictureFixture.numbered(8, 6), 2)));
		refused(() -> book.addTexture("x", texture(PictureFixture.numbered(8, 6), 0.5)));
		refused(() -> book.addBitmapData("x", null));
		refused(() -> book.addBitmapData("p", picture(2).toBitmapData()));
		Assert.equals(1, book.pageCount);
		Assert.equals(1, book.textureCount);
		Assert.equals(content, book.contentRevision);
		Assert.equals(0, news);
	}

	public function testBitmapsAreCopied():Void {
		var one = PictureFixture.numbered(8, 6), bitmap = texture(one).toBitmapData(), kept = book.addBitmapData("a", bitmap);
		bitmap.dispose();
		Assert.isNull(PageAudit.wrong(kept, one, 0));
		Assert.isTrue(book.getPage("a").ownsAsset);
		var data = kept.data;
		book.removePage("a");
		Assert.isTrue(data.disposed);
	}

	/** Only what the book was given, or is told to let go of, goes with its page. */
	public function testWhoseTheTexturesAre():Void {
		var theirs = picture(1), ours = picture(2), told = picture(3), data = [theirs.data, ours.data, told.data];
		book.addTexture("theirs", theirs);
		book.addTexture("ours", ours, true);
		book.addTexture("told", told);
		book.removePage("told", true);
		Assert.isTrue(data[2].disposed);
		book.clear();
		Assert.isTrue(data[1].disposed && !data[0].disposed);
		Assert.equals(0, book.pageCount + book.textureCount);
		book.addTexture("ours", picture(4), true);
		data = [book.getTexture("ours").data];
		book.dispose();
		book.dispose();
		Assert.isTrue(data[0].disposed);
	}

	public function testChangesAreToldInOrder():Void {
		var news:Array<String> = [];
		book.addEventListener(TextureBookEvent.CHANGE, (event:TextureBookEvent) -> {
			Assert.equals(book, event.book);
			news.push(Type.enumConstructor(event.changeType) + (event.page != null ? " " + event.page.id : "") + (event.entry != null ? " " + event.entry.id : ""));
		});
		function told(expected:Array<String>, what:Void->Void, ?pos:haxe.PosInfos):Void {
			var content = book.contentRevision, layout = book.layoutRevision;
			news = [];
			what();
			Assert.same(expected, news, pos);
			Assert.isTrue(expected.length > 0 ? book.contentRevision > content && book.layoutRevision > layout : book.contentRevision == content && book.layoutRevision == layout, pos);
		}
		told(["PAGE_ADDED p", "ENTRY_ADDED p e"], () -> book.addTexturePage("p", picture(1), "e"));
		told(["PAGE_ADDED q", "ENTRY_ADDED q q"], () -> book.addTexture("q", picture(1)));
		told(["ENTRY_REMOVED p e", "PAGE_REMOVED p"], () -> book.removePage("p"));
		told([], () -> book.removePage("p"));
		told(["ENTRY_REMOVED q q", "PAGE_REMOVED q", "CLEARED"], () -> book.clear());
	}

	/** Pages are layers of an array where the device has them, and give their layer back. */
	public function testPagesInAnArray():Void {
		var rig = GlRig.open();
		if (rig == null) {
			Assert.pass();
			return;
		}
		for (id in [null, "", "mine"]) {
			var book = new TextureBook(null, new TextureBookOptions(8, 6, 1, id, ADVANCED), rig.runtime), textures = [for (i in 0...4) picture(i + 1)], family = book.family;
			Assert.isTrue(book.advancedSupported);
			Assert.equals("ADVANCED", Type.enumConstructor(book.resolvedMode));
			Assert.isTrue(id == "mine" ? family.id == "mine" : family.id.length > 0);
			for (i in 0...3) book.addTexture("p" + i, textures[i]);
			for (i in 0...3) Assert.isTrue(book.getPageAt(i).layer == textures[i].data.arrayFamilyLayer && family.getTextureDataAt(book.getPageAt(i).layer) == textures[i].data);
			var layer = book.getPage("p1").layer;
			book.removePage("p1");
			Assert.isNull(textures[1].data.arrayFamily);
			Assert.isNull(family.getTextureDataAt(layer));
			book.addTexture("p3", textures[3]);
			// The layer that was given back is used again, however many the storage was made with
			for (id in ["p0", "p2", "p3"]) Assert.isTrue(book.getPage(id).layer < 3);
			// One that went to another array meanwhile is left where it is
			var other = new gx.textures.TextureArrayFamily("other");
			other.addTexture(textures[3]);
			book.removePage("p3");
			Assert.equals(other, textures[3].data.arrayFamily);
			other.dispose();
			book.dispose();
			Assert.isNull(book.family);
			for (texture in textures) Assert.isNull(texture.data.arrayFamily);
		}
		var plain = new TextureBook(null, new TextureBookOptions(8, 6, 1, "f"), rig.runtime);
		Assert.isTrue(plain.advancedSupported);
		Assert.isNull(plain.family);
		plain.dispose();
		rig.dispose();
	}

	public function testPagesAreLoaded():Void {
		var one = PictureFixture.numbered(8, 6), pages:Array<TextureBookPage> = [], textures:Array<Texture> = [], faults:Array<Dynamic> = [];
		files.pictures.set("a.png", one);
		files.pictures.set("small.png", PictureFixture.numbered(4, 4));
		files.later = true;
		book.loadTexture("a", "a.png", textures.push, faults.push);
		book.loadTexturePage("b", "a.png", pages.push, faults.push, "bee", false);
		book.loadTexturePage("c", "a.png", null);
		Assert.equals(0, book.pageCount);
		// They may come in any order
		files.arrive(true);
		files.later = false;
		Assert.same(["c", "b", "a"], book.getPageIds());
		Assert.equals(book.getTexture("a"), textures[0]);
		Assert.equals(book.getPage("b"), pages[0]);
		Assert.equals("bee", pages[0].entryId);
		Assert.isTrue(book.getPage("a").ownsAsset && !pages[0].ownsAsset);
		Assert.isNull(PageAudit.wrong(textures[0], one, 0));
		Assert.equals(0, faults.length);
		// What can't be had, or can't be taken, is told and not kept
		book.loadTexture("d", "none.png", textures.push, faults.push);
		Assert.equals(1, faults.length);
		book.loadTexture("d", "none.png", textures.push);
		book.loadTexture("d", "small.png", textures.push, faults.push);
		book.loadTexture("a", "a.png", textures.push, faults.push);
		Assert.equals(3, faults.length);
		Assert.equals(1, textures.length);
		Assert.equals(3, book.pageCount);
		for (texture in files.textures.slice(3)) Assert.isTrue(texture.data == null || texture.data.disposed);
		refused(() -> book.loadTexture("d", "", null));
		refused(() -> book.loadTexture("d", null, null));
	}

	public function testCompressedPagesAreLoaded():Void {
		var faults:Array<Dynamic> = [], textures:Array<Texture> = [];
		files.bytes.set("a.dds", ArtBackend.dds(8, 8));
		files.bytes.set("bad.dds", haxe.io.Bytes.alloc(40));
		var book = new TextureBook(new AssetManager(files), new TextureBookOptions(8));
		book.loadTexture("a", "a.dds", textures.push, faults.push);
		Assert.isTrue(textures.length == 1 && textures[0].data.isCompressed() && book.getTexture("a") == textures[0], '$faults');
		book.loadTexture("a", "a.dds", textures.push, faults.push);
		book.loadTexture("b", "bad.dds", textures.push, faults.push);
		book.loadTexture("b", "none.DDS", textures.push, faults.push);
		Assert.equals(3, faults.length);
		Assert.equals(1, book.pageCount);
		Assert.equals(1, textures.length);
		book.dispose();
		#if js
		// Without anyone to load it, a page can't come from a file here
		var alone = new TextureBook(null, new TextureBookOptions(8));
		alone.loadTexture("a", "a.dds", textures.push, faults.push);
		Assert.equals(4, faults.length);
		alone.dispose();
		#end
	}

	public function testADisposedBookRefusesEverything():Void {
		book.dispose();
		var calls:Array<Void->Void> = [
			() -> book.addTexture("a", picture(1)), () -> book.addBitmapData("a", null), () -> book.clear(), () -> book.getEntry("a"), () -> book.getEntryAt(0),
			() -> book.getEntryIdAt(0), () -> book.getEntryIds(), () -> book.getEntryIndex("a"), () -> book.getPage("a"), () -> book.getPageAt(0), () -> book.getPageIdAt(0),
			() -> book.getPageIds(), () -> book.getPageIndex("a"), () -> book.getTexture("a"), () -> book.hasPage("a"), () -> book.hasTexture("a"),
			() -> book.loadTexture("a", "a.png", null), () -> book.removePage("a")
		];
		for (i => call in calls) Assert.raises(call, StateError, 'call $i');
	}

	function picture(seed:Int):Texture return texture(PictureFixture.numbered(8, 6, null, seed));

	function texture(picture:PictureFixture, scale:Float = 1):Texture {
		var texture = Texture.fromPixels(picture.width, picture.height, picture.pixels.sub(0, picture.pixels.length), new TextureOptions(scale, false, false));
		made.push(texture);
		return texture;
	}

	static function refused(call:Void->Void, ?pos:haxe.PosInfos):Void Assert.raises(call, ArgumentError, pos);
}
