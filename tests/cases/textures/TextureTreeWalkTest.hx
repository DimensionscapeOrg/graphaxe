package cases.textures;

import gx.events.TextureTreeEvent;
import gx.math.Rectangle;
import gx.textures.DynamicTextureAtlas;
import gx.textures.DynamicTextureAtlasOptions;
import gx.textures.Texture;
import gx.textures.TextureOptions;
import gx.textures.TextureResourceChangeType;
import gx.textures.TextureTree;
import gx.textures.TextureTreeLease;
import gx.textures.TextureTreeOptions;
import support.GlRig;
import support.Lot;
import support.PageAudit;
import support.PictureFixture;
import utest.Assert;
import utest.Test;

/**
 * Pictures that come and go as one walks through a world, by lot, against a plain list of what should be there. After each
 * step every picture is whole and by itself, and nothing is kept for those that went. Where on a page a picture is, and
 * when the pages are tidied, is the tree's own business.
 */
class TextureTreeWalkTest extends Test {
	/** Of the tree of a walk, before it is made. */
	function prepare(options:TextureTreeOptions):Void {}

	/** What else to ask of the tree after each step, for a tree that tidies itself bit by bit. */
	function between(tree:TextureTree, step:Int):Void {}

	public function testWalks():Void {
		for (padding in 0...4) walk(new TextureTreeOptions(64, 64, padding), padding + 1, 260);
		walk(new TextureTreeOptions(96, 48, 1), 11, 260);
		walk(new TextureTreeOptions(64, 64, 1, 1, null, CPU, STANDARD, HYBRID), 12, 260);
		var premultiplied = new TextureTreeOptions(64, 64, 1);
		premultiplied.premultipliedAlpha = true;
		walk(premultiplied, 13, 260);
	}

	/** The same in an array of pages, where the device has them: every page is a layer of its own, and none is left behind. */
	public function testWalksInAnArray():Void {
		var rig = GlRig.open();
		if (rig == null) {
			Assert.pass();
			return;
		}
		for (padding in 1...3) walk(new TextureTreeOptions(64, 64, padding, 1, "walk", CPU, ADVANCED), padding + 20, 260, rig);
		rig.dispose();
	}

	function walk(options:TextureTreeOptions, seed:Int, steps:Int, ?rig:GlRig):Void {
		prepare(options);
		var lot = new Lot(seed), tree = new TextureTree(null, options, rig != null ? rig.runtime : null), kept = new Map<String, PictureFixture>();
		var leases:Array<{name:String, lease:TextureTreeLease, at:Rectangle, texture:Texture}> = [], next = 0, padding = options.padding, moved = 0, most = 0;
		var listed = new Map<String, Bool>();
		tree.addEventListener(TextureTreeEvent.CHANGE, (event:TextureTreeEvent) -> switch (event.changeType) {
			case TextureResourceChangeType.ENTRY_ADDED: listed.set(event.entryId, true);
			case TextureResourceChangeType.ENTRY_REMOVED: listed.remove(event.entryId);
			default:
		});
		for (step in 0...steps) {
			var names = [for (name in kept.keys()) name], what = lot.below(20);
			names.sort(Reflect.compare);
			var said = 'step $step of walk $seed';
			// More come than go for a while, and then the other way about
			if (names.length == 0 || what < (step % 100 < 60 ? 10 : 4)) {
				var name = "p" + next++, one = PictureFixture.numbered(1 + lot.below(16), 1 + lot.below(16), null, 1 + lot.below(6)), source = texture(one, options);
				switch (lot.below(4)) {
					case 0: tree.addPixels(name, one.width, one.height, one.pixels.sub(0, one.pixels.length), options.premultipliedAlpha);
					case 1:
						var begun = tree.beginPixels(name, one.width, one.height, one.pixels.sub(0, one.pixels.length), options.premultipliedAlpha);
						while (!begun.complete) begun.advance(400);
					case 2: tree.addTexture(name, source);
						// Another name for the same pixels
						if (lot.chance(2)) {
							tree.addTexture(name + "'", Texture.fromTexture(source, null, null, false, true));
							kept.set(name + "'", one);
						}
					default:
						var bitmap = source.toBitmapData();
						tree.addBitmapData(name, bitmap);
						bitmap.dispose();
				}
				kept.set(name, one);
				source.dispose();
			} else if (what < 16) {
				var name = lot.pick(names), held = Lambda.exists(leases, l -> l.name == name);
				Assert.equals(!held, tree.evict(name, lot.chance(3)), said);
				if (!held) kept.remove(name);
			} else if (what == 16) {
				if (tree.compact()) moved++;
			} else if (what == 17) {
				var name = lot.pick(names), was = kept.get(name), shared = Lambda.count(names, n -> kept.get(n) == was) > 1;
				var one = PictureFixture.numbered(was.width, was.height, null, 1 + lot.below(6));
				if (!shared) {
					tree.updatePixels(name, one.width, one.height, one.pixels.sub(0, one.pixels.length), options.premultipliedAlpha);
					kept.set(name, one);
				}
			} else if (what == 18 && leases.length < 3) {
				var name = lot.pick(names), lease = tree.retain(name);
				leases.push({name: name, lease: lease, at: lease.texture.region.clone(), texture: lease.texture});
			} else if (leases.length > 0) leases.splice(lot.below(leases.length), 1)[0].lease.release();
			between(tree, step);
			var fault = PageAudit.check(tree, kept, padding);
			Assert.isNull(fault, '$said: $fault');
			for (held in leases) Assert.isTrue(held.lease.texture == held.texture && held.texture.region.equals(held.at) && tree.getTexture(held.name) == held.texture,
				'$said: a picture that was held has moved');
			Assert.equals(Lambda.count(kept), Lambda.count(listed), '$said: who listens knows of another number of pictures');
			for (i => id in tree.getEntryIds()) Assert.isTrue(kept.exists(id) && listed.exists(id) && tree.getEntry(id).index == i && tree.getEntryIndex(id) == i, said);
			for (i => id in tree.getPageIds()) Assert.isTrue(tree.getPageAt(i).id == id && tree.getPage(id).index == i, said);
			if (tree.pageCount > most) most = tree.pageCount;
			if (tree.family != null) inArray(tree, said);
			if (fault != null) break;
		}
		Assert.isTrue(most > 1, 'walk $seed never filled a page');
		Assert.isTrue(moved > 0, 'walk $seed never tidied a page');
		for (held in leases) held.lease.release();
		for (name in kept.keys()) Assert.isTrue(tree.evict(name));
		Assert.equals(0, tree.pageCount);
		if (tree.family != null) for (layer in 0...tree.family.layerCount) Assert.isNull(tree.family.getTextureDataAt(layer));
		tree.dispose();
	}

	/** Every page is a layer of the family, no layer has two, and none has a page that went. */
	static function inArray(tree:TextureTree, said:String):Void {
		var layers = new Map<Int, String>(), full = 0;
		for (id in tree.getPageIds()) {
			var page = tree.getPage(id), data = page.texture.data;
			Assert.isTrue(page.layer >= 0 && !layers.exists(page.layer) && data != null && data.arrayFamily == tree.family && data.arrayFamilyLayer == page.layer
				&& tree.family.getTextureDataAt(page.layer) == data, '$said: page $id is not in the array as it says');
			layers.set(page.layer, id);
		}
		for (layer in 0...tree.family.layerCount) if (tree.family.getTextureDataAt(layer) != null) full++;
		Assert.equals(tree.pageCount, full, '$said: layers in use');
	}

	/** So many pictures of a size take the pages they need and no more. What a page holds is known, so this is a promise and not a guess. */
	public function testEqualPicturesFillTheirPages():Void {
		for (size in [6, 14, 30]) {
			var tree = new TextureTree(null, new TextureTreeOptions(64, 64, 1)), aPage = Std.int(64 / (size + 2)) * Std.int(64 / (size + 2));
			for (i in 0...aPage * 3) {
				tree.addPixels("p" + i, size, size, PictureFixture.numbered(size, size).pixels, false);
				Assert.equals(1 + Std.int(i / aPage), tree.pageCount);
			}
			tree.dispose();
		}
	}

	/** The room of one that goes is had again by one no larger, so that swapping pictures opens no page. */
	public function testRoomIsHadAgain():Void {
		var lot = new Lot(5), tree = new TextureTree(null, new TextureTreeOptions(64, 64, 1)), here = [for (i in 0...16) "p" + i];
		for (name in here) tree.addPixels(name, 14, 14, PictureFixture.numbered(14, 14).pixels, false);
		Assert.equals(1, tree.pageCount);
		for (i in 0...100) {
			var gone = here.splice(lot.below(here.length), 1)[0], width = 1 + lot.below(14), height = 1 + lot.below(14);
			tree.evict(gone);
			tree.addPixels("n" + i, width, height, PictureFixture.numbered(width, height).pixels, false);
			Assert.equals(1, tree.pageCount);
			tree.evict("n" + i);
			tree.addPixels(gone, 14, 14, PictureFixture.numbered(14, 14).pixels, false);
			Assert.equals(1, tree.pageCount);
			here.push(gone);
		}
		tree.dispose();
	}

	/**
	 * Pictures of all sizes, in the order they happen to come: no more pages than the packing of December 2026 needs.
	 * A better packer needs fewer, and then the number here should come down with it.
	 */
	public function testMixedPicturesTakeNoMorePagesThanTheyDid():Void {
		var lot = new Lot(9), tree = new TextureTree(null, new TextureTreeOptions(128, 128, 1)), area = 0;
		for (i in 0...300) {
			var width = 4 + lot.below(28), height = 4 + lot.below(28);
			area += (width + 2) * (height + 2);
			tree.addPixels("p" + i, width, height, PictureFixture.numbered(width, height).pixels, false);
		}
		var least = Math.ceil(area / (128 * 128));
		Assert.isTrue(tree.pageCount <= MIXED_PAGES, '${tree.pageCount} pages for pictures of $least');
		tree.dispose();
	}

	/** What it takes now. It may come down when pages are packed better, and mustn't go up. */
	static inline final MIXED_PAGES = 8;

	/**
	 * A game's minimap is one `DynamicTextureAtlas` that it adds equal squares to and then draws as a grid, so it
	 * needs the first of them at the top left and the others in rows after it, and throws when they aren't. Nothing else
	 * may count on where a picture is put. If this fails, changing it is a decision: the game's minimap has to change too.
	 */
	public function testTheMinimapsEqualSquaresLieInRows():Void {
		for (padding in [0, 1]) {
			var side = 16 - padding * 2, atlas = new DynamicTextureAtlas(null, new DynamicTextureAtlasOptions(64, 48, padding));
			for (i in 0...12) {
				var at = atlas.addPixels("s" + i, side, side, PictureFixture.numbered(side, side).pixels, false).region;
				Assert.equals((i % 4) * 16 + padding, Std.int(at.x));
				Assert.equals(Std.int(i / 4) * 16 + padding, Std.int(at.y));
			}
			Assert.isFalse(atlas.canFit(side, side));
			atlas.dispose();
		}
	}

	static function texture(picture:PictureFixture, options:TextureTreeOptions):Texture
		return Texture.fromPixels(picture.width, picture.height, picture.pixels.sub(0, picture.pixels.length), new TextureOptions(options.scale, false, options.premultipliedAlpha));
}
