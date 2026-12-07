package cases.textures;

import gx.display.BitmapData;
import gx.math.Rectangle;
import gx.textures.DynamicTextureAtlas;
import gx.textures.DynamicTextureAtlasBuildMode;
import gx.textures.Texture;
import gx.textures.TextureBatchMode;
import gx.textures.TextureResourceChangeType;
import gx.textures.TextureTree;
import gx.textures.TextureTreeLease;
import gx.textures.TextureTreeOptions;
import haxe.io.Bytes;
import support.PictureFixture;
import utest.Assert;
import utest.Test;

/** `TextureTree.tidy`: pages that are nearly empty go, what was on them is drawn from others, and nobody is told a lie. */
@:access(gx.textures.TextureData)
@:access(gx.textures.TextureTree)
@:access(gx.textures.TextureBook)
@:access(gx.textures._internal.TextureTreeTidier)
class TextureTreeTidyTest extends Test {
	static inline final PAGE = 64;

	var trees:Array<TextureTree>;
	var seed = 1;

	function setup():Void trees = [];

	function teardown():Void for (tree in trees) tree.dispose();

	public function testTheEmptiestPageGoes():Void {
		var tree = filled(27), events = log(tree), held = [for (i in 0...27) tree.getTexture("p" + i)], cut = Texture.fromTexture(held[2], new Rectangle(4, 4, 8, 8));
		Assert.equals(3, tree.pageCount);
		for (i in 0...27) if (i % 3 != 2) tree.evict("p" + i);
		Assert.floatEquals(9 * 18 * 18 / (3 * PAGE * PAGE), tree.occupancy);
		events.resize(0);
		var before = cut.placementRevision, data = cut.data;
		Assert.isTrue(tidy(tree) > 1);
		Assert.equals(1, tree.pageCount);
		Assert.isFalse(tree.tidy());
		for (i in 0...9) {
			// The same object, which was told where it is
			var texture = tree.getTexture("p" + (i * 3 + 2));
			Assert.equals(held[i * 3 + 2], texture);
			Assert.equals(tree.getPageAt(0).texture.data, texture.data);
			Assert.equals(tree.getPageAt(0), tree.getEntry("p" + (i * 3 + 2)).page);
			Assert.equals(texture, tree.getPageTexture(tree.getPageIdAt(0), "p" + (i * 3 + 2)));
			Assert.isTrue(shows(texture, i * 3 + 2, 16, 16));
		}
		Assert.isTrue(cut.placementRevision != before);
		Assert.isTrue(cut.data != data && cut.data == held[2].data);
		Assert.equals(held[2].region.x + 4, cut.region.x);
		Assert.equals(6, events.filter(e -> e == ENTRY_MOVED).length);
		Assert.equals(2, events.filter(e -> e == PAGE_REMOVED).length);
		Assert.equals(8, events.length);
	}

	/** Who is told of a move or of a page that went may dispose or clear the tree then and there. */
	public function testAListenerThatEndsIt():Void {
		for (type in [TextureResourceChangeType.ENTRY_MOVED, TextureResourceChangeType.PAGE_REMOVED]) for (disposes in [true, false]) {
			var tree = filled(12), told = 0;
			for (i in 0...12) if (i % 3 != 1) tree.evict("p" + i);
			tree.addEventListener(gx.events.TextureTreeEvent.CHANGE, event -> if (event.changeType == type && told++ == 0) {
				if (disposes) tree.dispose();
				else tree.clear();
			});
			tidy(tree);
			Assert.isTrue(told > 0);
			if (disposes) {
				Assert.raises(() -> tree.tidy(), gx.errors.StateError);
				continue;
			}
			Assert.equals(0, tree.pageCount);
			var again = picture(3, 16, 16);
			Assert.isTrue(shows(tree.addTexture("again", again), 3, 16, 16));
			again.dispose();
			Assert.equals(0, tidy(tree));
		}
	}

	/** Whatever is read of a cut texture first is of where it is now. */
	public function testACutTextureIsWhereItsOwnIs():Void {
		for (read in 0...4) {
			var tree = filled(12), whole = tree.getTexture("p10"), cut = Texture.fromTexture(Texture.fromTexture(whole, new Rectangle(2, 2, 12, 12)), new Rectangle(2, 1, 8, 9));
			var bytes = PictureFixture.numbered(16, 16, null, 10);
			for (i in 0...12) if (i % 3 != 1) tree.evict("p" + i);
			var data = cut.data;
			tidy(tree);
			Assert.isTrue(whole.data != data);
			switch read {
				case 0: Assert.isTrue(whole.data == cut.data);
				case 1: Assert.equals(whole.region.x + 4, cut.region.x);
				case 2: Assert.equals(whole.placementRevision, cut.placementRevision);
				case _:
					var seen = BitmapData.fromTexture(cut), wrong = 0;
					for (y in 0...9) for (x in 0...8) {
						var color = bytes.get(x + 4, y + 3);
						if (seen.getPixel(x, y) != ((color & 0xFF) << 16 | (color & 0xFF00) | (color >> 16 & 0xFF))) wrong++;
					}
					Assert.equals(0, wrong);
					seen.dispose();
			}
			Assert.equals(whole.region.y + 3, cut.region.y);
			Assert.isTrue(whole.data == cut.data);
		}
	}

	/** The room there is is what decides, not how it lies: as few pages as there can be, or nearly. */
	public function testNothingToGainIsLeftAlone():Void {
		var tree = filled(18), events = log(tree);
		Assert.equals(0, tidy(tree));
		// One more than the other page has room for
		tree.evict("p0");
		for (i in 0...7) tree.evict("p" + (9 + i));
		events.resize(0);
		tidy(tree);
		Assert.equals(2, tree.pageCount);
		Assert.equals(0, events.length);
		tree.evict("p1");
		tidy(tree);
		Assert.equals(1, tree.pageCount);
	}

	/** By default a page only goes if the others keep room for half a page after that: the next picture doesn't bring it back. */
	public function testThereIsRoomToSpare():Void {
		var tree = filled(18);
		tree.options.tidySpareRoom = new TextureTreeOptions().tidySpareRoom;
		Assert.equals(0.5, tree.options.tidySpareRoom);
		// 18 by 18 with their edges, of 64 by 64: six of them are the half of a page
		for (i in 0...18) {
			tidy(tree);
			var before = tree.pageCount;
			Assert.equals(18 - i > 6 ? 2 : 1, before, '${18 - i} of them');
			tree.evict("p" + (i % 2 * 9 + (i >> 1)));
		}
		var other = new TextureTreeOptions();
		other.tidySpareRoom = 0.25;
		other.tidyRestSeconds = 3;
		Assert.equals(0.25, other.clone().tidySpareRoom);
		Assert.equals(3.0, other.clone().tidyRestSeconds);
	}

	/** And only once nothing came or went for a second. What it has begun it ends all the same. */
	public function testItWaitsWhileThingsComeAndGo():Void {
		var tree = filled(18);
		tree.options.tidyRestSeconds = new TextureTreeOptions().tidyRestSeconds;
		Assert.equals(1.0, tree.options.tidyRestSeconds);
		var later = (seconds:Float) -> tree.tidier._changedAt -= seconds * 1000000;
		for (i in 0...18) if (i % 3 > 0) tree.evict("p" + i);
		Assert.isFalse(tree.tidy(1000, 100));
		later(0.9);
		Assert.isFalse(tree.tidy(1000, 100));
		// One more goes
		tree.evict("p0");
		Assert.isFalse(tree.tidy(1000, 100));
		later(0.9);
		Assert.isFalse(tree.tidy(1000, 100));
		Assert.isNull(tree.tidier.page);
		later(0.2);
		Assert.isTrue(tree.tidy(1000, 100));
		Assert.notNull(tree.tidier.page);
		var late = picture(40, 16, 16);
		tree.addTexture("late", late);
		late.dispose();
		Assert.isTrue(tidy(tree) > 0);
		Assert.equals(1, tree.pageCount);
		Assert.isTrue(shows(tree.getTexture("late"), 40, 16, 16));
	}

	public function testARetainedEntryNeverMoves():Void {
		var tree = filled(18);
		for (i in 0...18) if (i % 9 > 2) tree.evict("p" + i);
		var lease = tree.retain("p1"), data = lease.texture.data, region = lease.texture.region.clone(), page = lease.entry.page;
		// Its page stays, and the other goes to it
		tidy(tree);
		Assert.equals(1, tree.pageCount);
		Assert.equals(page, tree.getPageAt(0));
		same(data, region, lease.texture);

		// Someone takes hold of it when half of its page has gone already
		var again = filled(18);
		for (i in 0...18) if (i % 9 > 3) again.evict("p" + i);
		var moved = 0, pinned:TextureTreeLease = null;
		again.addEventListener(gx.events.TextureTreeEvent.CHANGE, event -> if (event.changeType == ENTRY_MOVED && ++moved == 2) for (id in again.getEntryIds()) {
			var entry = again.getEntry(id);
			if (pinned == null && entry.page != event.page) pinned = again.retain(id);
		});
		tidy(again);
		Assert.notNull(pinned);
		Assert.equals(1, pinned.texture.placementRevision == 0 ? 1 : 0);
		Assert.isTrue(again.getPage(pinned.entry.pageId) != null);
		for (id in again.getEntryIds()) Assert.isTrue(shows(again.getTexture(id), Std.parseInt(id.substr(1)), 16, 16));
		// The rest of it can be let go of
		var second = again.retain(pinned.entry.id);
		pinned.release();
		second.release();
		tidy(again);
		Assert.equals(1, again.pageCount);
		lease.release();
	}

	/** Two names for one picture go together, and a third one finds it where it is then. */
	public function testNamesThatSharePixelsGoTogether():Void {
		var tree = filled(9), source = picture(100, 16, 16);
		tree.addTexture("whole", source);
		tree.addTexture("mirror", Texture.fromTexture(source, new Rectangle(0, 0, 16, 16), null, false, true));
		var whole = tree.getTexture("whole"), mirror = tree.getTexture("mirror");
		Assert.equals(2, tree.pageCount);
		tree.evict("p4");
		tidy(tree);
		Assert.equals(1, tree.pageCount);
		same(whole.data, whole.region, mirror);
		Assert.isTrue(mirror.flipX && !whole.flipX);
		Assert.isTrue(shows(whole, 100, 16, 16));
		tree.addTexture("third", source);
		Assert.equals(1, tree.pageCount);
		same(whole.data, whole.region, tree.getTexture("third"));
		// The room is given back with the last name of it
		var taken = tree.occupancy;
		tree.evict("whole");
		tree.evict("third");
		Assert.equals(taken, tree.occupancy);
		tree.evict("mirror");
		Assert.isTrue(tree.occupancy < taken);
		source.dispose();
	}

	public function testLittleIsCopiedAtATime():Void {
		var tree = tree(), large = picture(1, 40, 60);
		tree.addTexture("small", picture(2, 16, 16));
		tree.addTexture("large", large);
		tree.addTexture("other", picture(3, 40, 60));
		Assert.equals(2, tree.pageCount);
		tree.evict("other");
		// One that fits beside, but whose page has to take the rest in turn
		tree.addTexture("again", picture(3, 40, 60));
		tree.evict("large");
		var texture = tree.getTexture("again"), calls = 0, from = texture.data;
		while (tree.pageCount > 1 && calls < 100) {
			var bytes = copied(tree, () -> tree.tidy(1000, 1000));
			Assert.isTrue(bytes <= 1000, 'Copied $bytes bytes');
			calls++;
			if (tree.pageCount > 1 && texture.data != from) break;
		}
		tidy(tree);
		Assert.equals(1, tree.pageCount);
		Assert.isTrue(shows(tree.getTexture("again"), 3, 40, 60) && shows(tree.getTexture("small"), 2, 16, 16));
		// With no time or bytes nothing is copied, and with little time little is
		tree.addTexture("large", large);
		tree.evict("again");
		Assert.equals(0, copied(tree, () -> tree.tidy(1000, 0)));
		Assert.raises(() -> tree.tidy(-1));
		// No time at all is little, but nothing wrong
		tree.tidy(0);
		Assert.raises(() -> tree.tidy(1, -1));
		Assert.raises(() -> tree.tidy(Math.NaN));
	}

	/** Other pixels while it is on its way: what is drawn in the end is what it has then. */
	public function testAPictureThatChangesOnItsWay():Void {
		var tree = filled(9), pixels = PictureFixture.numbered(16, 16, null, 50).pixels, others = PictureFixture.numbered(16, 16, null, 60).pixels;
		tree.addPixels("late", 16, 16, pixels, false);
		tree.evict("p8");
		for (_ in 0...4) tree.tidy(1000, 200);
		Assert.equals(2, tree.pageCount);
		tree.updatePixels("late", 16, 16, others, false);
		tidy(tree, 200);
		Assert.equals(1, tree.pageCount);
		Assert.isTrue(shows(tree.getTexture("late"), 60, 16, 16));
	}

	/** Rather than another page, an arriving picture gets room that was only spoken for. */
	public function testArrivalsComeFirst():Void {
		var tree = filled(18);
		for (i in 9...18) if (i != 9) tree.evict("p" + i);
		tree.evict("p0");
		tree.tidy(1000, 100);
		Assert.notNull(tree.tidier.page);
		for (i in 0...9) tree.addTexture("new" + i, picture(200 + i, 16, 16));
		Assert.equals(2, tree.pageCount);
		tidy(tree);
		for (i in 0...9) Assert.isTrue(shows(tree.getTexture("new" + i), 200 + i, 16, 16));
		Assert.isTrue(shows(tree.getTexture("p9"), 9, 16, 16));
	}

	#if js
	/** Arrays of two pages: one that is half empty is given up where the other has room for its page. */
	public function testArraysAreGivenUp():Void {
		var tree = filled(36, 2), book = tree.getDefaultBook();
		Assert.equals(TextureBatchMode.ADVANCED, tree.resolvedMode);
		Assert.equals(4, tree.pageCount);
		Assert.equals(2, book.familyAllocators.length);
		Assert.equals("tidy", tree.family.id);
		Assert.equals("tidy#2", tree.getTexture("p35").data.arrayFamily.id);
		// Full pages, one in each array: no page can be emptied into another
		for (i in 0...9) tree.evict("p" + i);
		for (i in 18...27) tree.evict("p" + i);
		Assert.equals(2, book.familyAllocators.length);
		tidy(tree);
		Assert.equals(2, tree.pageCount);
		Assert.equals(1, book.familyAllocators.length);
		for (i in 9...18) Assert.isTrue(shows(tree.getTexture("p" + i), i, 16, 16));
		for (i in 27...36) Assert.isTrue(shows(tree.getTexture("p" + i), i, 16, 16));
		Assert.equals(tree.getTexture("p9").data.arrayFamily, tree.getTexture("p35").data.arrayFamily);
		Assert.isFalse(tree.tidy());
	}
	#end

	/** Pictures that come, go, change and are held, with a little tidying in between, by itself and in arrays. */
	public function testAnyOrderOfThings():Void {
		var dropped = 0, moves = 0, full = 0.0, several = 0;
		for (round in 0...40) {
			seed = round * 7919 + 3;
			var tree = tree(#if js round % 2 == 1 ? 1 + below(4) : 0 #else 0 #end), there:Array<{id:String, seed:Int, w:Int, h:Int, texture:Texture}> = [], leases:Array<{lease:TextureTreeLease, data:Dynamic, region:Rectangle}> = [];
			tree.addEventListener(gx.events.TextureTreeEvent.CHANGE, event -> if (event.changeType == ENTRY_MOVED) moves++);
			for (step in 0...120) {
				switch (below(10)) {
					case 0, 1, 2, 3 if (step < 90):
						var w = 1 + below(30), h = 1 + below(30), id = "e" + step, source = picture(step, w, h);
						there.push({id: id, seed: step, w: w, h: h, texture: tree.addTexture(id, source)});
						source.dispose();
					case 4, 5, 6 if (there.length > 0):
						var one = there[below(there.length)];
						if (tree.evict(one.id, below(4) == 0)) there.remove(one);
						else Assert.isTrue(tree.getEntry(one.id).retainCount > 0);
					case 7 if (there.length > 0):
						var one = there[below(there.length)];
						one.seed += 1000;
						tree.updatePixels(one.id, one.w, one.h, PictureFixture.numbered(one.w, one.h, null, one.seed).pixels, false);
					case 8 if (there.length > 0):
						if (leases.length < 2) {
							var lease = tree.retain(there[below(there.length)].id);
							leases.push({lease: lease, data: lease.texture.data, region: lease.texture.region.clone()});
						} else leases.shift().lease.release();
					default:
				}
				var pages = tree.pageCount;
				tree.tidy(1000, below(3) == 0 ? 0 : 1 + below(4000));
				dropped += pages - tree.pageCount;
				for (held in leases) same(held.data, held.region, held.lease.texture);
				if (step % 10 == 9) check(tree, there);
			}
			for (held in leases) held.lease.release();
			tidy(tree);
			check(tree, there);
			if (there.length == 0) Assert.equals(0, tree.pageCount);
			else if (tree.pageCount > 1) {
				full += tree.occupancy;
				several++;
			}
		}
		Assert.isTrue(full > several * 0.4, 'Pages are ${full / several} full');
		Assert.isTrue(dropped > 20 && moves > 200, '$dropped pages went, $moves moves');
	}

	/** Everything is there with its edge round it, on the page it says, and nothing lies over anything else. */
	function check(tree:TextureTree, there:Array<{id:String, seed:Int, w:Int, h:Int, texture:Texture}>):Void {
		var bad:Array<String> = [], places:Array<{data:Dynamic, rect:Rectangle}> = [], counts = 0, area = 0.0;
		for (one in there) {
			var entry = tree.getEntry(one.id);
			if (entry.texture != one.texture) bad.push(one.id + " is another texture");
			if (entry.page.texture.data != one.texture.data || !entry.page.active) bad.push(one.id + " is on another page");
			if (!shows(one.texture, one.seed, one.w, one.h)) bad.push(one.id + " has other pixels");
			var rect = new Rectangle(one.texture.region.x - 1, one.texture.region.y - 1, one.w + 2, one.h + 2);
			for (other in places) if (other.data == one.texture.data && other.rect.intersects(rect)) bad.push(one.id + " lies over another");
			places.push({data: one.texture.data, rect: rect});
			area += rect.width * rect.height;
		}
		for (id in tree.getPageIds()) {
			var page = tree.getPage(id);
			counts += page.entryCount;
			var order = @:privateAccess (cast page.atlas : DynamicTextureAtlas).placesInOrder, names = 0;
			for (i in 0...order.length) {
				names += order[i].names.length;
				if (i > 0 && !order[i - 1].comesBefore(order[i])) bad.push(id + " has its places out of order");
			}
			if (names != page.entryCount) bad.push('$id has $names names in its places, not ${page.entryCount}');
			if (page.texture.data.arrayFamily != null && page.texture.data.arrayFamily.getTextureDataAt(page.layer) != page.texture.data) bad.push(id + " is on another layer");
		}
		if (counts != there.length) bad.push(counts + " entries, not " + there.length);
		if (tree.textureCount != there.length) bad.push('${tree.textureCount} textures, not ${there.length}');
		var ids = tree.getEntryIds();
		if (ids.length != there.length) bad.push('${ids.length} ids, not ${there.length}');
		for (i in 0...ids.length) if (tree.getEntry(ids[i]).index != i || tree.getEntryIndex(ids[i]) != i || tree.getEntryIdAt(i) != ids[i]) bad.push(ids[i] + " has another index");
		// What is spoken for counts as taken until it is let go of
		if (tree.tidier == null || tree.tidier.page == null)
			if (Math.abs(area - tree.occupancy * tree.pageCount * PAGE * PAGE) > 0.01) bad.push('$area pixels are taken, not ${tree.occupancy * tree.pageCount * PAGE * PAGE}');
		Assert.equals("", bad.join(", "));
	}

	/** A tree with `count` pictures of 16 by 16, nine to a page. */
	function filled(count:Int, layers:Int = 0):TextureTree {
		var tree = tree(layers);
		for (i in 0...count) {
			var source = picture(i, 16, 16);
			tree.addTexture("p" + i, source);
			source.dispose();
		}
		return tree;
	}

	function tree(layers:Int = 0):TextureTree {
		var options = new TextureTreeOptions(PAGE, PAGE, 1, 1.0, "tidy", DynamicTextureAtlasBuildMode.CPU, layers > 0 ? ADVANCED : STANDARD);
		options.layersPerFamily = layers;
		options.tidySpareRoom = options.tidyRestSeconds = 0;
		// All a tree wants to know of its runtime here
		var runtime:gx.runtime.GraphaxeRuntime = #if js layers > 0 ? js.Syntax.code("{0}", {supportsTextureArrays: () -> true}) : null #else null #end;
		var tree = new TextureTree(null, options, runtime);
		trees.push(tree);
		return tree;
	}

	/** Tidies to the end. @return How many calls had more to do. */
	static function tidy(tree:TextureTree, maxBytes:Int = 1000):Int {
		var calls = 0;
		while (tree.tidy(1000, maxBytes)) if (++calls > 5000) {
			Assert.fail("It never ends");
			break;
		}
		return calls;
	}

	static function log(tree:TextureTree):Array<TextureResourceChangeType> {
		var events = [];
		tree.addEventListener(gx.events.TextureTreeEvent.CHANGE, event -> events.push(event.changeType));
		return events;
	}

	/** How many bytes of the pages `run` wrote. */
	static function copied(tree:TextureTree, run:() -> Bool):Int {
		var pages = [for (id in tree.getPageIds()) tree.getPage(id).texture.data], revisions = [for (data in pages) data.__revision], bytes = 0;
		run();
		for (i in 0...pages.length) if (!pages[i].disposed) {
			var changed = pages[i].__dirtyRegionsSince(revisions[i]);
			if (changed != null) for (rect in changed) bytes += Std.int(rect.width * rect.height * 4);
		}
		return bytes;
	}

	static function picture(seed:Int, w:Int, h:Int):Texture return PictureFixture.numbered(w, h, null, seed).texture();

	/** Whether the pixels are those of `picture(seed, w, h)`, with its edge repeated round it. */
	static function shows(texture:Texture, seed:Int, w:Int, h:Int):Bool {
		var expected = PictureFixture.numbered(w, h, null, seed), data = texture.data, x = Std.int(texture.region.x), y = Std.int(texture.region.y);
		if (texture.region.width != w || texture.region.height != h) return false;
		for (row in -1...h + 1) for (column in -1...w + 1) {
			var inX = column < 0 ? 0 : column == w ? w - 1 : column, inY = row < 0 ? 0 : row == h ? h - 1 : row;
			if (data.pixels.getInt32(((y + row) * data.width + x + column) * 4) != expected.get(inX, inY)) return false;
		}
		return true;
	}

	static function same(data:Dynamic, region:Rectangle, texture:Texture):Void {
		Assert.equals(data, texture.data);
		Assert.isTrue(region.equals(texture.region), 'It was at $region and is at ${texture.region}');
	}

	function below(n:Int):Int {
		seed = (seed * 1103515245 + 12345) & 0x7FFFFFFF;
		return (seed >> 8) % n;
	}
}
