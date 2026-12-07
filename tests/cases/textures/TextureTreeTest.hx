package cases.textures;

import gx.assets.PackedTextureVariantFamily;
import gx.errors.ArgumentError;
import gx.errors.StateError;
import gx.events.TextureTreeEvent;
import gx.math.Rectangle;
import gx.textures.CompressedTextureData;
import gx.textures.Texture;
import gx.textures.TextureAtlas;
import gx.textures.TextureBookOptions;
import gx.textures.TextureData;
import gx.textures.TextureOptions;
import gx.textures.TextureTree;
import gx.textures.TextureTreeOptions;
import gx.textures.TextureTreePolicy;
import haxe.io.Bytes;
import support.GlRig;
import support.PageAudit;
import support.PictureFixture;
import utest.Assert;
import utest.Test;

/** What a texture tree keeps for whoever uses it: names, entries, pages, the news of changes, and the pictures themselves. */
class TextureTreeTest extends Test {
	var trees:Array<TextureTree>;
	var made:Array<Texture>;

	function setup():Void {
		trees = [];
		made = [];
	}

	function teardown():Void {
		for (tree in trees) tree.dispose();
		for (texture in made) texture.dispose();
	}

	public function testANewTreeIsEmpty():Void {
		var tree = tree(64);
		Assert.equals(0, tree.pageCount);
		Assert.equals(0, tree.textureCount);
		Assert.same([], tree.getEntryIds());
		Assert.same([], tree.getPageIds());
		Assert.same([TextureTree.DEFAULT_BOOK_ID], tree.getBookIds());
		Assert.isNull(tree.family);
		Assert.isFalse(tree.advancedSupported);
		Assert.equals("STANDARD", Type.enumConstructor(tree.requestedMode));
		Assert.equals("STANDARD", Type.enumConstructor(tree.resolvedMode));
		// Its options are a copy: changing the caller's afterwards changes nothing
		var options = new TextureTreeOptions(64, 32, 2), other = new TextureTree(null, options);
		options.pageWidth = 128;
		Assert.equals(64, other.options.pageWidth);
		Assert.equals(32, other.options.pageHeight);
		other.dispose();
		other = new TextureTree();
		Assert.equals(1024, other.options.pageWidth);
		other.dispose();
	}

	/** Arrays need a runtime that has them. Without one, ordinary textures are used and the tree says so. */
	public function testAdvancedWithoutArraysIsStandard():Void {
		var tree = new TextureTree(null, new TextureTreeOptions(64, 64, 1, 1, null, CPU, ADVANCED));
		trees.push(tree);
		Assert.equals("ADVANCED", Type.enumConstructor(tree.requestedMode));
		Assert.equals("STANDARD", Type.enumConstructor(tree.resolvedMode));
		Assert.isNull(tree.family);
		Assert.isNull(tree.addTexture("a", picture(8, 8)).data.arrayFamily);
	}

	public function testPicturesAreFoundByNameNumberAndEntry():Void {
		var tree = tree(64), a = tree.addTexture("a", picture(8, 6)), b = tree.addBitmapData("b", picture(5, 7, 2).toBitmapData());
		Assert.equals(2, tree.textureCount);
		Assert.same(["a", "b"], tree.getEntryIds());
		Assert.equals(a, tree.getTexture("a"));
		Assert.equals(b, tree.getTexture("b"));
		Assert.isTrue(tree.hasTexture("a") && !tree.hasTexture("c") && !tree.hasTexture(null));
		Assert.isNull(tree.getTexture("c"));
		Assert.isNull(tree.getTexture(null));
		Assert.isNull(tree.getEntry("c"));
		var entry = tree.getEntry("b");
		Assert.equals("b", entry.id);
		Assert.equals(1, entry.index);
		Assert.equals(b, entry.texture);
		Assert.equals(tree, entry.tree);
		Assert.isTrue(entry.available && entry.managed);
		Assert.equals(entry, tree.getEntryAt(1));
		Assert.equals("a", tree.getEntryIdAt(0));
		Assert.isNull(tree.getEntryIdAt(-1));
		Assert.isNull(tree.getEntryIdAt(2));
		Assert.isNull(tree.getEntryAt(2));
		Assert.equals(1, tree.getEntryIndex("b"));
		Assert.equals(-1, tree.getEntryIndex("c"));
		// The list given is a copy
		tree.getEntryIds().push("x");
		Assert.equals(2, tree.getEntryIds().length);
		Assert.equals("c", tree.addPixels("c", 2, 2, PictureFixture.numbered(2, 2).pixels, false) == tree.getTexture("c") ? "c" : "another");
		// What is before one that goes keeps its number, and what is after moves up
		Assert.isTrue(tree.evict("b"));
		Assert.isFalse(entry.available);
		Assert.isNull(entry.tree);
		Assert.isNull(entry.texture);
		Assert.isNull(entry.pageId);
		Assert.equals(-1, entry.index);
		Assert.equals(0, tree.getEntryIndex("a"));
		Assert.equals(1, tree.getEntryIndex("c"));
		Assert.equals(1, tree.getEntry("c").index);
		Assert.equals("c", tree.getEntryAt(1).id);
	}

	public function testPagesAreFoundByNameAndNumber():Void {
		var tree = tree(32);
		for (i in 0...3) tree.addTexture("p" + i, picture(30, 30, i + 1));
		Assert.equals(3, tree.pageCount);
		var ids = tree.getPageIds();
		Assert.equals(3, ids.length);
		for (i in 0...3) {
			var page = tree.getPageAt(i);
			Assert.equals(ids[i], page.id);
			Assert.equals(ids[i], tree.getPageIdAt(i));
			Assert.equals(i, tree.getPageIndex(ids[i]));
			Assert.equals(i, page.index);
			Assert.equals(page, tree.getPage(ids[i]));
			Assert.isTrue(tree.hasPage(ids[i]) && page.active && page.managed && page.ownsAsset);
			Assert.equals(1, page.entryCount);
			Assert.equals(-1, page.layer);
			Assert.equals(TextureTree.DEFAULT_BOOK_ID, page.bookId);
			Assert.equals(tree, page.tree);
			Assert.equals(tree.getTexture("p" + i).data, page.texture.data);
			Assert.isTrue(tree.hasAtlas(ids[i]) && tree.getAtlas(ids[i]) == page.atlas && page.atlas != null);
		}
		Assert.isNull(tree.getPageIdAt(-1));
		Assert.isNull(tree.getPageIdAt(3));
		Assert.isNull(tree.getPage(null));
		Assert.isNull(tree.getPageAt(3));
		Assert.equals(-1, tree.getPageIndex(null));
		Assert.equals(-1, tree.getPageIndex("none"));
		Assert.isFalse(tree.hasPage(null) || tree.hasPage("none") || tree.hasAtlas("none"));
		Assert.isNull(tree.getAtlas("none"));

		var gone = tree.getPageAt(1), data = gone.texture.data;
		tree.evict("p1");
		Assert.equals(2, tree.pageCount);
		Assert.isFalse(gone.active);
		Assert.isNull(gone.tree);
		Assert.isNull(gone.getTexture());
		Assert.same([], gone.getTextures());
		Assert.equals(-1, gone.index);
		Assert.equals(0, gone.entryCount);
		Assert.isTrue(data.disposed);
		Assert.equals(1, tree.getPageIndex(ids[2]));
		Assert.equals(ids[2], tree.getPageAt(1).id);
	}

	/** Every way in gives the same picture, with its edge repeated, and refuses what it can't take without leaving anything behind. */
	public function testEveryWayInPacksThePicture():Void {
		for (padding in [0, 1, 3]) {
			var tree = tree(64, padding), kept = new Map<String, PictureFixture>();
			for (i => name in ["texture", "bitmap", "pixels", "begun"]) kept.set(name, PictureFixture.numbered(7 + i, 9 - i, null, i + 1));
			tree.addTexture("texture", texture(kept["texture"]));
			tree.addBitmapData("bitmap", texture(kept["bitmap"]).toBitmapData());
			tree.addPixels("pixels", 9, 7, kept["pixels"].pixels, false);
			var begun = tree.beginPixels("begun", 10, 6, kept["begun"].pixels, false), steps = 0;
			Assert.isFalse(begun.complete);
			// It takes as many rows as it is allowed bytes for, and with too few for one it takes none
			Assert.equals(0, begun.advance((10 + padding * 2) * 4 - 1));
			while (!begun.complete) {
				Assert.equals((10 + padding * 2) * 4, begun.advance((10 + padding * 2) * 4));
				steps++;
			}
			Assert.equals(6 + padding * 2, steps);
			Assert.equals(0, begun.advance(10000));
			ok(PageAudit.check(tree, kept, padding));
			var changed = PictureFixture.numbered(9, 7, null, 6), before = tree.getTexture("pixels"), at = before.region.clone();
			tree.updatePixels("pixels", 9, 7, changed.pixels, false);
			kept.set("pixels", changed);
			Assert.equals(before, tree.getTexture("pixels"));
			Assert.isTrue(before.region.equals(at));
			ok(PageAudit.check(tree, kept, padding));
			changed = PictureFixture.numbered(8, 8, null, 5);
			kept.set("bitmap", changed);
			Assert.equals(tree.getTexture("bitmap"), tree.updateBitmapData("bitmap", texture(changed).toBitmapData()));
			ok(PageAudit.check(tree, kept, padding));
		}
	}

	public function testWhatCannotBeAddedIsRefusedAndNothingChanges():Void {
		var tree = tree(32), bytes = Bytes.alloc(8 * 8 * 4), news = 0;
		tree.addTexture("a", picture(8, 8));
		tree.addEventListener(TextureTreeEvent.CHANGE, _ -> news++);
		var content = tree.contentRevision, layout = tree.layoutRevision;
		for (name in ["a", "", null]) {
			refused(() -> tree.addTexture(name, picture(4, 4)));
			refused(() -> tree.addBitmapData(name, picture(4, 4).toBitmapData()));
			refused(() -> tree.addPixels(name, 8, 8, bytes, false));
			refused(() -> tree.beginPixels(name, 8, 8, bytes, false));
		}
		refused(() -> tree.addTexture("b", null));
		refused(() -> tree.addBitmapData("b", null));
		for (add in [tree.addPixels, (id, w, h, b, p) -> tree.beginPixels(id, w, h, b, p).texture]) {
			refused(() -> add("b", 0, 8, bytes, false));
			refused(() -> add("b", 8, 0, bytes, false));
			refused(() -> add("b", 8, 8, null, false));
			refused(() -> add("b", 8, 7, bytes, false));
			refused(() -> add("b", 8, 8, bytes, true));
			refused(() -> add("b", 31, 1, Bytes.alloc(31 * 4), false));
			refused(() -> add("b", 1, 31, Bytes.alloc(31 * 4), false));
		}
		// Of another scale, already let go, or larger than a page
		refused(() -> tree.addTexture("b", texture(PictureFixture.numbered(8, 8), 2)));
		var gone = PictureFixture.numbered(4, 4).texture();
		gone.dispose();
		refused(() -> tree.addTexture("b", gone));
		refused(() -> tree.addTexture("b", picture(31, 4)));
		refused(() -> tree.addTexture("b", picture(4, 31)));
		refused(() -> tree.addBitmapData("b", picture(31, 4).toBitmapData()));
		refused(() -> tree.addBitmapData("b", picture(4, 31).toBitmapData()));
		refused(() -> tree.addTexture("b", compressed(8)));
		refused(() -> tree.updatePixels("b", 8, 8, bytes, false));
		refused(() -> tree.updatePixels("a", 8, 7, Bytes.alloc(8 * 7 * 4), false));
		refused(() -> tree.updateBitmapData("b", picture(8, 8).toBitmapData()));
		refused(() -> tree.updateBitmapData("a", null));
		refused(() -> tree.retain("b"));
		Assert.equals(1, tree.textureCount);
		Assert.equals(1, tree.pageCount);
		Assert.equals(content, tree.contentRevision);
		Assert.equals(layout, tree.layoutRevision);
		Assert.equals(0, news);
		ok(PageAudit.check(tree, ["a" => PictureFixture.numbered(8, 8)], 1));
		// The largest that does fit is taken, on a page of its own
		tree.addTexture("whole", picture(30, 30, 2));
		tree.addPixels("whole too", 30, 30, PictureFixture.numbered(30, 30, null, 3).pixels, false);
		Assert.equals(3, tree.pageCount);
	}

	/** With `allowDirectOverflow` what is too large, or compressed, is kept as it is, beside the pages. */
	public function testWhatIsTooLargeIsKeptBesideThePages():Void {
		var tree = tree(32, 1, 1, MANAGED, true), large = PictureFixture.numbered(40, 20), source = texture(large), whole = PictureFixture.numbered(32, 32, null, 2);
		tree.addTexture("small", picture(8, 8));
		var kept = tree.addTexture("large", source);
		Assert.isTrue(kept != source && kept.data != source.data);
		Assert.equals(40, kept.nativeWidth);
		same(large, kept);
		same(large, tree.addBitmapData("bitmap", source.toBitmapData()));
		Assert.equals(3, tree.pageCount);
		var page = tree.getEntry("large").page;
		Assert.isTrue(page.managed && page.ownsAsset && tree.getEntry("bitmap").page.ownsAsset);
		Assert.isNull(page.bookId);
		Assert.isNull(page.atlas);
		Assert.same([], page.getNames());
		Assert.same([], page.getTextures());
		Assert.isNull(page.getTexture("x"));
		Assert.equals(1, page.index);
		Assert.equals(1, tree.getPageIndex(page.id));
		Assert.isNull(tree.getEntry("large").sourceName);
		// One just the size of a page is a page of the book, so it comes before those that aren't
		same(whole, tree.addTexture("page", texture(whole)));
		Assert.equals(TextureTree.DEFAULT_BOOK_ID, tree.getEntry("page").page.bookId);
		Assert.equals(1, tree.getEntry("page").page.index);
		Assert.equals(2, page.index);
		Assert.equals(3, tree.getEntry("bitmap").page.index);
		Assert.equals(page.id, tree.getPageIdAt(2));
		Assert.equals(3, tree.getPageIndex(tree.getEntry("bitmap").pageId));
		// Compressed pictures too, as they are
		var packed = compressed(8), copy = tree.addTexture("packed", packed);
		Assert.isTrue(copy.data.isCompressed() && copy.data != packed.data && copy.data.compressed == packed.data.compressed);
		refused(() -> tree.addTexture("part", Texture.fromTexture(packed, new Rectangle(0, 0, 4, 8))));
		refused(() -> tree.addTexture("part", Texture.fromTexture(packed, new Rectangle(4, 0, 4, 8))));
		refused(() -> tree.addTexture("part", Texture.fromTexture(packed, new Rectangle(0, 0, 8, 4))));
		refused(() -> tree.addTexture("turned", Texture.fromTexture(packed, null, null, true)));
		refused(() -> tree.addTexture("mirrored", Texture.fromTexture(packed, null, null, false, true)));
		refused(() -> tree.addTexture("mirrored", Texture.fromTexture(packed, null, null, false, false, true)));
		refused(() -> tree.addTexture("framed", Texture.fromTexture(packed, null, new Rectangle(0, 0, 9, 9))));
		Assert.equals(5, tree.pageCount);
		refused(() -> tree.updateBitmapData("large", source.toBitmapData()));
		refused(() -> tree.updatePixels("large", 40, 20, large.pixels, false));
		Assert.isFalse(tree.compact(page.id));
		// It goes with its name, and what it was made from is the caller's still
		var data = kept.data;
		Assert.isTrue(tree.evict("large"));
		Assert.isTrue(data.disposed);
		Assert.isFalse(source.data.disposed);
		Assert.isFalse(page.active);
		Assert.equals(4, tree.pageCount);
		Assert.equals(2, tree.getEntry("bitmap").page.index);
		var rest = [for (id in tree.getEntryIds()) tree.getTexture(id).data];
		tree.clear();
		for (data in rest) Assert.isTrue(data.disposed);
		Assert.equals(0, tree.pageCount);
	}

	public function testOtherNamesForAPicture():Void {
		var tree = tree(64), a = tree.addTexture("a", picture(8, 8));
		tree.addTexture("b", picture(8, 8, 2));
		tree.registerAlias("hero", "a");
		tree.registerAlias("villain", "b");
		// A name for a name is one for the picture
		tree.registerAlias("lead", "hero");
		Assert.equals(a, tree.getTexture("hero"));
		Assert.equals("a", tree.getAliasEntryId("lead"));
		Assert.equals("a", tree.getEntry("lead").id);
		Assert.equals(1, tree.getEntryIndex("villain"));
		Assert.isTrue(tree.hasTexture("hero") && tree.hasAlias("hero") && !tree.hasAlias("a") && !tree.hasAlias(null));
		Assert.isNull(tree.getAliasEntryId(null));
		Assert.isNull(tree.getAliasEntryId("a"));
		Assert.same(["hero", "villain", "lead"], tree.getAliasIds());
		Assert.equals(2, tree.textureCount);
		tree.registerAlias("hero", "b");
		Assert.equals(3, tree.getAliasIds().length);
		Assert.equals("b", tree.getEntry("hero").id);
		tree.registerPageAlias("by page", tree.getEntry("a").pageId, "a");
		Assert.equals("a", tree.getAliasEntryId("by page"));
		refused(() -> tree.registerAlias("", "a"));
		refused(() -> tree.registerAlias(null, "a"));
		refused(() -> tree.registerAlias("a", "b"));
		refused(() -> tree.registerAlias("x", "none"));
		refused(() -> tree.registerAlias("x", null));
		refused(() -> tree.registerPageAlias("x", tree.getEntry("a").pageId, "none"));
		refused(() -> tree.registerPageAlias("x", "none"));
		tree.removeAlias("villain");
		tree.removeAlias("villain");
		tree.removeAlias(null);
		Assert.isFalse(tree.hasTexture("villain"));
		// The other names go with the picture, and with no others
		Assert.isTrue(tree.evict("hero"));
		Assert.isFalse(tree.hasTexture("b") || tree.hasAlias("hero"));
		Assert.same(["lead", "by page"], tree.getAliasIds());
		tree.clearAliases();
		Assert.same([], tree.getAliasIds());
		Assert.isFalse(tree.hasTexture("lead"));
		Assert.isTrue(tree.hasTexture("a"));
	}

	/** Who listens hears of each change once, when it is made, with the numbers it left. */
	public function testChangesAreToldInOrder():Void {
		var tree = tree(32, 1, 1, HYBRID), news:Array<String> = [];
		tree.addEventListener(TextureTreeEvent.CHANGE, (event:TextureTreeEvent) -> {
			Assert.equals(tree, event.tree);
			Assert.equals(tree.contentRevision, event.contentRevision);
			Assert.equals(tree.layoutRevision, event.layoutRevision);
			news.push(Type.enumConstructor(event.changeType) + (event.entryId != null ? " " + event.entryId : "") + (event.page == null ? "" : event.page.managed ? " on ours" : " on theirs"));
		});
		function told(expected:Array<String>, content:Int, layout:Int, what:Void->Void, ?pos:haxe.PosInfos):Void {
			var before = tree.contentRevision, laid = tree.layoutRevision;
			news = [];
			what();
			Assert.same(expected, news, pos);
			Assert.equals(content, tree.contentRevision - before, pos);
			Assert.equals(layout, tree.layoutRevision - laid, pos);
		}
		told(["PAGE_ADDED on ours", "ENTRY_ADDED a on ours"], 1, 1, () -> tree.addTexture("a", picture(8, 8)));
		told(["PAGE_UPDATED on ours", "ENTRY_ADDED b on ours"], 1, 0, () -> tree.addTexture("b", picture(8, 8, 2)));
		told(["PAGE_UPDATED a on ours"], 1, 0, () -> tree.updatePixels("a", 8, 8, PictureFixture.numbered(8, 8, null, 3).pixels, false));
		told(["PAGE_UPDATED a on ours"], 1, 0, () -> tree.updateBitmapData("a", picture(8, 8, 4).toBitmapData()));
		told(["PAGE_ADDED on theirs"], 1, 1, () -> tree.addTexturePage("fixed", picture(32, 32)));
		told(["ENTRY_REMOVED a on ours", "PAGE_UPDATED on ours"], 1, 0, () -> tree.evict("a"));
		told(["ENTRY_REMOVED b on ours", "PAGE_REMOVED on ours"], 1, 1, () -> tree.evict("b"));
		told([], 0, 0, () -> Assert.isFalse(tree.evict("b")));
		told(["ENTRY_REMOVED fixed on theirs", "PAGE_REMOVED on theirs"], 1, 1, () -> tree.removePage("fixed"));
		told([], 0, 0, () -> tree.removePage("fixed"));
		told(["CLEARED"], 1, 1, () -> tree.clear());
		told(["CLEARED"], 1, 1, () -> tree.clearManaged());
		told([], 0, 0, () -> Assert.isFalse(tree.compact()));
	}

	/** Sheets and whole pages made beforehand, beside what is packed as it comes. */
	public function testFixedPagesBesidePackedPictures():Void {
		var tree = tree(32, 1, 1, HYBRID), sheet = PictureFixture.numbered(32, 32), atlas = new TextureAtlas(texture(sheet)), root = picture(32, 32, 2);
		atlas.addRegion("one", new Rectangle(0, 0, 8, 8));
		atlas.addRegion("two", new Rectangle(8, 4, 6, 10));
		tree.addTexture("packed", picture(8, 8, 3));
		var page = tree.addAtlas("sheet", atlas), whole = tree.addTexturePage("whole", root, "root");
		Assert.equals(3, tree.pageCount);
		Assert.same(["packed", "sheet/one", "sheet/two", "root"], tree.getEntryIds());
		Assert.isFalse(page.managed || page.ownsAsset || tree.getEntry("sheet/one").managed);
		Assert.equals(2, page.entryCount);
		Assert.equals("two", tree.getEntry("sheet/two").sourceName);
		same(sheet.cut(8, 4, 6, 10), tree.getTexture("sheet/two"));
		same(sheet.cut(8, 4, 6, 10), tree.getPageTexture("sheet", "two"));
		same(sheet.cut(8, 4, 6, 10), page.getTexture("two"));
		same(sheet, tree.getPageTexture("sheet"));
		same(sheet, tree.getPageTexture("sheet", ""));
		Assert.same(["one", "two"], page.getNames());
		Assert.same(["two"], page.getNames("t"));
		Assert.equals(2, page.getTextures().length);
		Assert.equals(root, tree.getTexture("root"));
		Assert.equals("root", tree.getPageEntry("whole").id);
		Assert.isTrue(tree.hasPageTexture("whole") && tree.hasPageTexture("sheet", "one") && !tree.hasPageTexture("sheet", "three") && !tree.hasPageTexture("none"));
		Assert.isNull(tree.getPageTexture("none"));
		Assert.isNull(tree.getPageEntry("none"));
		Assert.isNull(tree.getPageEntry(null));
		Assert.isNull(tree.getPageEntry("sheet", "three"));
		Assert.isFalse(tree.hasAtlas("whole"));
		tree.registerPageAlias("first", "sheet", "one");
		tree.registerPageAlias("all", "whole");
		Assert.equals("sheet/one", tree.getAliasEntryId("first"));
		Assert.equals("root", tree.getAliasEntryId("all"));
		// These aren't the tree's to throw out or move, and packed pages aren't the caller's
		Assert.raises(() -> tree.evict("root"), StateError);
		Assert.raises(() -> tree.removePage(tree.getEntry("packed").pageId), StateError);
		Assert.isFalse(tree.compact("sheet") || tree.compact(whole) || tree.compact("none"));
		Assert.raises(() -> tree.compact(5), ArgumentError);
		// Clearing what was packed leaves them
		tree.clearManaged();
		Assert.same(["sheet/one", "sheet/two", "root"], tree.getEntryIds());
		Assert.equals(2, tree.pageCount);
		Assert.equals(0, page.index);
		tree.removePage("sheet");
		Assert.isFalse(page.active || tree.hasTexture("sheet/one") || tree.hasAlias("first"));
		Assert.isFalse(atlas.texture.data.disposed);
		Assert.equals(1, tree.getEntryIndex("root") + tree.pageCount);
		// Only what the tree was given to own goes with its page
		tree.addAtlas("sheet", atlas, "s:");
		Assert.same(["root", "s:one", "s:two"], tree.getEntryIds());
		tree.removePage("sheet", true);
		Assert.isNull(atlas.texture);
		tree.clear();
		Assert.isFalse(root.data.disposed);
		Assert.isFalse(tree.hasTexture("root"));
		var owned = picture(32, 32, 4), sheetOwned = new TextureAtlas(texture(sheet)), third = picture(32, 32, 5);
		tree.addTexturePage("owned", owned, null, true);
		tree.addAtlas("owned sheet", sheetOwned, null, true);
		tree.addTexturePage("third", third, null, true);
		tree.removePage("third");
		Assert.isNull(third.data);
		tree.clear();
		Assert.isNull(owned.data);
		Assert.isNull(sheetOwned.texture);
	}

	public function testFixedPagesThatCannotBeTaken():Void {
		var tree = tree(32, 1, 1, HYBRID), good = picture(32, 32), atlas = new TextureAtlas(good);
		refused(() -> tree.addAtlas("x", null));
		refused(() -> tree.addTexturePage("x", null));
		refused(() -> tree.addTexturePage("x", picture(31, 32)));
		refused(() -> tree.addTexturePage("x", picture(32, 31)));
		refused(() -> tree.addTexturePage("x", texture(PictureFixture.numbered(32, 32), 2)));
		refused(() -> tree.addAtlas("x", new TextureAtlas(picture(16, 32))));
		refused(() -> tree.addTexturePage("", good));
		refused(() -> tree.addTexturePage(null, good));
		refused(() -> tree.addTexturePageToBook("none", "x", good));
		refused(() -> tree.addAtlasToBook("none", "x", atlas));
		Assert.equals(0, tree.pageCount);
		tree.addTexturePageToBook("", "x", good);
		refused(() -> tree.addTexturePage("x", picture(32, 32)));
		refused(() -> tree.addAtlas("x", new TextureAtlas(picture(32, 32))));
		Assert.equals(1, tree.pageCount);
	}

	/** A page's name is its own among all books. */
	public function testAPageOfThatNameInAnotherBook():Void {
		var tree = tree(32, 1, 1, HYBRID);
		tree.addBook("small", new TextureBookOptions(16, 16));
		tree.addTexturePage("x", picture(32, 32));
		refused(() -> tree.addTexturePageToBook("small", "x", picture(16, 16)));
		refused(() -> tree.addAtlasToBook("small", "x", new TextureAtlas(picture(16, 16))));
		tree.addTexturePageToBook("small", "y", picture(16, 16));
		refused(() -> tree.addTexturePage("y", picture(32, 32)));
		Assert.same(["x", "y"], tree.getPageIds());
		Assert.equals(32.0, tree.getTexture("x").width);
	}

	/** A tree takes only the kind of pages it was made for. */
	public function testAPolicyDecidesWhatIsTaken():Void {
		var managed = tree(32), fixed = tree(32, 1, 1, FIXED), bytes = PictureFixture.numbered(4, 4).pixels;
		Assert.raises(() -> managed.addTexturePage("p", picture(32, 32)), StateError);
		Assert.raises(() -> managed.addAtlas("p", new TextureAtlas(picture(32, 32))), StateError);
		managed.addTexture("a", picture(4, 4));
		Assert.raises(() -> fixed.addTexture("a", picture(4, 4)), StateError);
		Assert.raises(() -> fixed.addBitmapData("a", picture(4, 4).toBitmapData()), StateError);
		Assert.raises(() -> fixed.addPixels("a", 4, 4, bytes, false), StateError);
		Assert.raises(() -> fixed.beginPixels("a", 4, 4, bytes, false), StateError);
		fixed.addTexturePage("p", picture(32, 32));
		Assert.equals(1, fixed.pageCount);
		Assert.raises(() -> fixed.updatePixels("p", 32, 32, PictureFixture.numbered(32, 32).pixels, false), ArgumentError);
		var hybrid = tree(32, 1, 1, HYBRID);
		hybrid.addTexturePage("p", picture(32, 32));
		Assert.raises(() -> hybrid.updateBitmapData("p", picture(32, 32).toBitmapData()), ArgumentError);
	}

	/** Pages of other sizes and scales are kept in books of their own, one after another. */
	public function testBooksOfOtherSizes():Void {
		var tree = tree(32, 1, 1, HYBRID);
		tree.addBook("large", new TextureBookOptions(64, 48, 2));
		tree.addBook("same");
		Assert.same([TextureTree.DEFAULT_BOOK_ID, "large", "same"], tree.getBookIds());
		Assert.isTrue(tree.hasBook("large") && !tree.hasBook("none") && !tree.hasBook(null));
		refused(() -> tree.addBook("large"));
		refused(() -> tree.addBook(""));
		refused(() -> tree.addBook(null));
		var third = tree.addTexturePageToBook("same", "third", picture(32, 32)),
			second = tree.addTexturePageToBook("large", "second", texture(PictureFixture.numbered(64, 48), 2)), first = tree.addTexturePage("first", picture(32, 32));
		refused(() -> tree.addTexturePageToBook("large", "x", picture(32, 32)));
		refused(() -> tree.addTexturePageToBook("large", "x", picture(64, 48)));
		Assert.equals(3, tree.pageCount);
		Assert.same(["first", "second", "third"], tree.getPageIds());
		for (i => page in [first, second, third]) {
			Assert.equals(i, page.index);
			Assert.equals(page, tree.getPageAt(i));
			Assert.equals(page.id, tree.getPageIdAt(i));
			Assert.equals([TextureTree.DEFAULT_BOOK_ID, "large", "same"][i], page.bookId);
		}
		Assert.isNull(tree.getPageIdAt(3));
		tree.addAtlasToBook("large", "fourth", new TextureAtlas(texture(PictureFixture.numbered(64, 48), 2)));
		Assert.equals(2, tree.getPageIndex("fourth"));
		Assert.equals(3, third.index);
		tree.removePage("second");
		Assert.equals(2, third.index);
		Assert.equals(1, tree.getPageIndex("fourth"));
	}

	/** Pictures are packed close again where others went, and who holds an entry has the right picture afterwards. */
	public function testCompactingKeepsEveryPicture():Void {
		var tree = tree(64), kept = new Map<String, PictureFixture>(), news:Array<String> = [];
		for (i in 0...9) {
			var one = PictureFixture.numbered(6 + i, 14 - i, null, i % 6 + 1);
			kept.set("p" + i, one);
			tree.addTexture("p" + i, texture(one));
		}
		for (i in [0, 3, 4]) {
			tree.evict("p" + i);
			kept.remove("p" + i);
		}
		var entry = tree.getEntry("p5"), revision = entry.revision, content = tree.contentRevision, layout = tree.layoutRevision;
		tree.addEventListener(TextureTreeEvent.CHANGE, (event:TextureTreeEvent) -> news.push(Type.enumConstructor(event.changeType)));
		Assert.isTrue(tree.compact());
		Assert.same(["PAGE_UPDATED"], news);
		Assert.equals(content + 1, tree.contentRevision);
		Assert.equals(layout, tree.layoutRevision);
		Assert.isTrue(entry.available && entry.revision > revision);
		Assert.equals(entry, tree.getEntry("p5"));
		ok(PageAudit.check(tree, kept, 1));
		// As one goes
		Assert.isTrue(tree.evict("p1", true));
		kept.remove("p1");
		ok(PageAudit.check(tree, kept, 1));
		tree.evict("p2");
		kept.remove("p2");
		Assert.isTrue(tree.compact(tree.getPageIdAt(0)));
		ok(PageAudit.check(tree, kept, 1));
	}

	/** Who holds a lease has the picture where it was, whatever is asked of the tree. */
	public function testALeaseKeepsAPictureInPlace():Void {
		var tree = tree(64), kept = new Map<String, PictureFixture>();
		for (i in 0...4) {
			var one = PictureFixture.numbered(10, 10, null, i + 1);
			kept.set("p" + i, one);
			tree.addTexture("p" + i, texture(one));
		}
		var lease = tree.retain("p3"), held = lease.texture, at = held.region.clone(), data = held.data;
		Assert.equals(tree.getEntry("p3"), lease.entry);
		Assert.isFalse(lease.released);
		Assert.isFalse(tree.evict("p3"));
		Assert.isTrue(tree.evict("p0", true));
		kept.remove("p0");
		Assert.isFalse(tree.compact());
		Assert.isFalse(tree.compact(tree.getEntry("p3").page));
		for (clear in [tree.clear, tree.clearManaged, tree.dispose]) Assert.raises(clear, StateError);
		Assert.isTrue(held.region.equals(at) && held.data == data && tree.getTexture("p3") == held);
		ok(PageAudit.check(tree, kept, 1));
		lease.release();
		lease.release();
		Assert.isTrue(lease.released);
		Assert.isNull(lease.texture);
		Assert.isNull(lease.entry);
		Assert.equals(0, tree.getEntry("p3").retainCount);
		Assert.isTrue(tree.compact());
		ok(PageAudit.check(tree, kept, 1));
		Assert.isTrue(tree.evict("p3"));
	}

	/** Of a lease on a page that isn't packed, only what touches that page is refused. */
	public function testALeaseOnAFixedPage():Void {
		var tree = tree(32, 1, 1, HYBRID);
		tree.addTexturePage("fixed", picture(32, 32));
		tree.addTexture("packed", picture(8, 8));
		var lease = tree.retain("fixed");
		Assert.raises(() -> tree.removePage("fixed"), StateError);
		Assert.raises(() -> tree.clear(), StateError);
		tree.clearManaged();
		Assert.same(["fixed"], tree.getEntryIds());
		lease.release();
		tree.removePage("fixed");
		Assert.equals(0, tree.pageCount);
	}

	public function testClearingGivesEverythingBack():Void {
		var tree = tree(32);
		for (i in 0...3) tree.addTexture("p" + i, picture(20, 20, i + 1));
		var entries = [for (i in 0...3) tree.getEntry("p" + i)], pages = [for (i in 0...3) tree.getPageAt(i)], data = [for (page in pages) page.texture.data];
		tree.registerAlias("x", "p1");
		tree.clear();
		for (i in 0...3) Assert.isTrue(data[i].disposed && !entries[i].available && !pages[i].active);
		Assert.equals(0, tree.pageCount);
		Assert.equals(0, tree.textureCount);
		Assert.same([], tree.getAliasIds());
		// And it can be used again
		tree.addTexture("p1", picture(20, 20));
		ok(PageAudit.check(tree, ["p1" => PictureFixture.numbered(20, 20)], 1));
	}

	public function testADisposedTreeRefusesEverything():Void {
		var tree = new TextureTree(null, new TextureTreeOptions(32, 32, 1)), data = tree.addTexture("a", picture(8, 8)).data, one = picture(4, 4);
		tree.dispose();
		tree.dispose();
		Assert.isTrue(data.disposed);
		Assert.isNull(tree.family);
		var calls:Array<Void->Void> = [
			() -> tree.addTexture("b", one), () -> tree.addBitmapData("b", null), () -> tree.addPixels("b", 1, 1, null, false),
			() -> tree.beginPixels("b", 1, 1, null, false), () -> tree.updatePixels("a", 1, 1, null, false), () -> tree.retain("a"),
			() -> tree.validateBitmapUpdates(), () -> tree.addBook("b"), () -> tree.addAtlas("b", null), () -> tree.addTexturePage("b", null), () -> tree.clear(),
			() -> tree.clearManaged(), () -> tree.getEntry("a"), () -> tree.getEntryAt(0), () -> tree.getEntryIdAt(0), () -> tree.getEntryIds(),
			() -> tree.getEntryIndex("a"), () -> tree.getAliasEntryId("a"), () -> tree.getAliasIds(), () -> tree.getAtlas("a"), () -> tree.getPage("a"),
			() -> tree.getPageAt(0), () -> tree.getPageIdAt(0), () -> tree.getPageIds(), () -> tree.getPageIndex("a"), () -> tree.getTexture("a"),
			() -> tree.getPageEntry("a"), () -> tree.getPageTexture("a"), () -> tree.hasPage("a"), () -> tree.hasAlias("a"), () -> tree.hasAtlas("a"),
			() -> tree.hasTexture("a"), () -> tree.hasPageTexture("a"), () -> tree.clearAliases(), () -> tree.getBookIds(), () -> tree.hasBook("a"),
			() -> tree.compact(), () -> tree.evict("a"), () -> tree.registerAlias("b", "a"), () -> tree.registerPageAlias("b", "a"), () -> tree.removeAlias("a"),
			() -> tree.removePage("a"), () -> tree.loadTexture("b", "b.png", null), () -> tree.loadTexturePage("b", "b.png", null),
			() -> tree.loadAtlas("b", "b.png", "b.xml", null)
		];
		for (i => call in calls) Assert.raises(call, StateError, 'call $i');
	}

	// -- What the tests are made with

	function tree(page:Int, padding:Int = 1, scale:Float = 1, ?policy:TextureTreePolicy, overflow:Bool = false):TextureTree {
		var tree = new TextureTree(null, new TextureTreeOptions(page, page, padding, scale, null, CPU, STANDARD, policy, overflow));
		trees.push(tree);
		return tree;
	}

	function picture(width:Int, height:Int, seed:Int = 1):Texture return texture(PictureFixture.numbered(width, height, null, seed));

	public function testCompactingWhatIsCompactKeepsThePictures():Void {
		var tree = new TextureTree(null, new TextureTreeOptions(64, 64, 1)), one = PictureFixture.numbered(8, 8);
		tree.addPixels("a", 8, 8, one.pixels, false);
		Assert.isFalse(tree.compact());
		var fault = PageAudit.check(tree, ["a" => one], 1);
		Assert.isNull(fault, fault);
		tree.dispose();
	}

	public function testACompactedPageStaysInItsArray():Void {
		var rig = GlRig.open();
		if (rig == null) {
			Assert.pass();
			return;
		}
		var tree = new TextureTree(null, new TextureTreeOptions(64, 64, 1, 1, "f", CPU, ADVANCED), rig.runtime);
		for (name in ["a", "b"]) tree.addPixels(name, 8, 8, PictureFixture.numbered(8, 8).pixels, false);
		tree.evict("a");
		Assert.isTrue(tree.compact());
		Assert.equals(tree.family, tree.getTexture("b").data.arrayFamily);
		Assert.equals(tree.getTexture("b").data, tree.getPageAt(0).texture.data);
		tree.dispose();
		rig.dispose();
	}

	function texture(picture:PictureFixture, scale:Float = 1):Texture {
		var texture = Texture.fromPixels(picture.width, picture.height, picture.pixels.sub(0, picture.pixels.length), new TextureOptions(scale, false, false));
		made.push(texture);
		return texture;
	}

	function compressed(size:Int):Texture {
		var level = new CompressedTextureLevel(size, size, Bytes.alloc(size * size));
		var data = new CompressedTextureData(PackedTextureVariantFamily.BC7, 0x8E8C, size, size, [level], "a.dds");
		var texture = new Texture(new TextureData(size, size, null, false, null, new TextureOptions(1, false, false), data));
		made.push(texture);
		return texture;
	}

	static function same(picture:PictureFixture, texture:Texture, ?pos:haxe.PosInfos):Void Assert.isNull(PageAudit.wrong(texture, picture, 0), pos);

	static function ok(fault:Null<String>, ?pos:haxe.PosInfos):Void Assert.isNull(fault, fault, pos);

	static function refused(call:Void->Void, ?pos:haxe.PosInfos):Void Assert.raises(call, ArgumentError, pos);
}
