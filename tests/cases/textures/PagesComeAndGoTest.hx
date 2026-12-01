package cases.textures;

import gx.math.Rectangle;
import gx.textures.DynamicTextureAtlas;
import gx.textures.DynamicTextureAtlasOptions;
import gx.textures.Texture;
import gx.textures.TextureOptions;
import gx.textures.TextureTree;
import gx.textures.TextureTreeOptions;
import gx.textures._internal.ShelfAtlasPacker;
import haxe.io.Bytes;
import utest.Assert;
import utest.Test;

/** Pages that pictures come to and go from, in any order. */
class PagesComeAndGoTest extends Test {
	var seed = 1;

	function setup():Void seed = 1;

	/** Whatever comes and goes, no two share a pixel, and a page says it has room when it has. */
	public function testNothingOverlapsAndNothingIsLost():Void {
		var size = 64, packer = new ShelfAtlasPacker(size, size), taken = Bytes.alloc(size * size), here:Array<Rectangle> = [], refused = 0;
		for (step in 0...3000) {
			if (here.length > 0 && below(5) < 2) {
				var gone = here.splice(below(here.length), 1)[0];
				Assert.isTrue(packer.release(gone, 1));
				mark(taken, size, gone, 0);
			} else {
				var width = 1 + below(14), height = 1 + below(14), fits = packer.canFit(width, height, 1), place = packer.reserve(width, height, 1);
				Assert.equals(fits, place != null);
				if (fits) Assert.isTrue(hasRoom(taken, size, width + 2, height + 2), 'step $step: $width by $height');
				if (place == null) refused++;
				else {
					Assert.isTrue(place.x >= 1 && place.y >= 1 && place.right <= size - 1 && place.bottom <= size - 1);
					Assert.equals(0, count(taken, size, place));
					mark(taken, size, place, 1);
					here.push(place);
				}
			}
			var area = 0;
			for (i in 0...taken.length) area += taken.get(i);
			Assert.equals(area, packer.usedArea);
		}
		Assert.isTrue(refused > 100, 'Only $refused were refused: the page was never full');
		for (place in here) Assert.isTrue(packer.release(place, 1));
		Assert.equals(0, packer.usedArea);
		// The room is all in one piece again
		Assert.isTrue(packer.canFit(size - 2, size - 2, 1));
	}

	public function testOnlyWhatWasGivenIsTakenBack():Void {
		var packer = new ShelfAtlasPacker(32, 32), place = packer.reserve(8, 6, 1);
		Assert.isFalse(packer.release(null, 1));
		Assert.isFalse(packer.release(new Rectangle(place.x, place.y, 8, 7), 1));
		Assert.isFalse(packer.release(new Rectangle(place.x + 24, place.y, 8, 6), 1));
		Assert.isTrue(packer.release(place, 1));
		Assert.isFalse(packer.release(place, 1));
		// Nor twice, or in part, while others are here: two pictures would get the same room
		var here = [for (_ in 0...3) packer.reserve(8, 6, 1)], area = packer.usedArea;
		Assert.isTrue(packer.release(here[1], 1));
		Assert.isFalse(packer.release(here[1], 1));
		Assert.isFalse(packer.release(new Rectangle(here[1].x + 2, here[1].y + 2, 2, 2), 1));
		Assert.isFalse(packer.release(new Rectangle(here[2].right + 2, here[2].y, 1, 1), 1));
		Assert.isFalse(packer.release(new Rectangle(1, 20, 4, 4), 1));
		Assert.equals(area - 80, packer.usedArea);
		var again = packer.reserve(8, 6, 1);
		Assert.isTrue(again.equals(here[1]));
		for (one in [here[0], again, here[2]]) Assert.isTrue(packer.release(one, 1));
		Assert.equals(0, packer.usedArea);
		Assert.isNull(packer.reserve(0, 4, 0));
		Assert.isNull(packer.reserve(4, 4, -1));
		Assert.isFalse(packer.canFit(31, 4, 1));
		Assert.notNull(packer.reserve(30, 30, 1));
		packer.reset();
		Assert.equals(0, packer.usedArea);
		Assert.isTrue(packer.canFit(32, 32, 0));
	}

	/** A sheet that is cut in equal squares can be made on a page: they lie in rows from the top left, as a grid's do. */
	public function testEqualPicturesLieInAGrid():Void {
		for (padding in 0...3) {
			var packer = new ShelfAtlasPacker(64, 64), side = 16 - padding * 2;
			for (round in 0...3) {
				var places:Array<Rectangle> = [];
				for (i in 0...16) {
					var place = packer.reserve(side, side, padding);
					Assert.equals(padding + (i % 4) * 16, Std.int(place.x));
					Assert.equals(padding + Std.int(i / 4) * 16, Std.int(place.y));
					places.push(place);
				}
				Assert.isFalse(packer.canFit(side, side, padding));
				// And again once the page was emptied, in whichever order
				while (places.length > 0) Assert.isTrue(packer.release(places.splice(below(places.length), 1)[0], padding));
			}
		}
	}

	/** A low picture beside a tall one leaves room under it, and the row leaves some at its end. */
	public function testAFullRowGivesBackWhatItsPicturesLeft():Void {
		var packer = new ShelfAtlasPacker(100, 100);
		packer.reserve(40, 60, 0);
		packer.reserve(40, 10, 0);
		// Too wide for the row: it is closed, and the end of it is 20 wide
		var next = packer.reserve(30, 30, 0);
		Assert.isTrue(next.x == 40 && next.y == 10, 'It lies at $next');
		var end = packer.reserve(20, 60, 0);
		Assert.isTrue(end.x == 80 && end.y == 0, 'It lies at $end');
		// Too high for another row under it: the rest is given back as well
		Assert.isFalse(packer.canFit(100, 50, 0));
		Assert.notNull(packer.reserve(100, 40, 0));
	}

	/** What is given back is one with what is free beside it, in whichever order it is. */
	public function testRoomBesideRoomIsOne():Void {
		var packer = new ShelfAtlasPacker(64, 64), places = [for (_ in 0...16) packer.reserve(16, 16, 0)];
		// Each row from its right, and the rows from the lowest but one
		for (row in [2, 1, 0]) for (column in [3, 1, 2, 0]) packer.release(places[row * 4 + column], 0);
		Assert.isFalse(packer.canFit(64, 49, 0));
		var region = packer.reserve(64, 48, 0);
		Assert.equals(0.0, region.x);
		Assert.equals(0.0, region.y);
		packer.release(region, 0);
		for (_ in 0...20) {
			packer.reset();
			places = [for (_ in 0...16) packer.reserve(16, 16, 0)];
			while (places.length > 0) packer.release(places.splice(below(places.length), 1)[0], 0);
			Assert.isTrue(packer.canFit(64, 64, 0));
		}
	}

	/** A page whose last picture goes is kept: a new one is 4 MB at 1024 by 1024, and the tree throws the page away. */
	public function testAnEmptiedPageIsUsedAgain():Void {
		var atlas = new DynamicTextureAtlas(null, new DynamicTextureAtlasOptions(64, 64, 1)), page = atlas.texture;
		var red = picture(20, 20, 0xFFFF0000), blue = picture(10, 12, 0xFF0000FF);
		Assert.equals(0.0, atlas.occupancy);
		atlas.addTexture("red", red);
		Assert.floatEquals(22 * 22 / 4096, atlas.occupancy);
		Assert.isTrue(atlas.evict("red"));
		Assert.equals(page, atlas.texture);
		Assert.equals(0.0, atlas.occupancy);
		Assert.isTrue(atlas.canFit(62, 62));
		var added = atlas.addTexture("blue", blue), data = atlas.texture.data;
		// With its edge round it, where red was
		for (y in -1...13) for (x in -1...11)
			Assert.equals(0xFF, data.pixels.get(((Std.int(added.region.y) + y) * 64 + Std.int(added.region.x) + x) * 4 + 2));
		for (y in -1...13) for (x in -1...11)
			Assert.equals(0, data.pixels.get(((Std.int(added.region.y) + y) * 64 + Std.int(added.region.x) + x) * 4));
		atlas.dispose();
		red.dispose();
		blue.dispose();
	}

	/** Entries are placed in units, and the page is in pixels. */
	public function testRoomOnAPageOfAnotherScaleIsGivenBack():Void {
		for (scale in [2.0, 3.0, 1.5]) {
			var options = new DynamicTextureAtlasOptions(64, 64, 1, scale), atlas = new DynamicTextureAtlas(null, options);
			var one = picture(28, 28, 0xFF00FF00, scale), all:Array<Texture> = [];
			for (i in 0...4) {
				// Each a picture of its own, not another name for the first
				all.push(picture(28, 28, 0xFF00FF00 + i, scale));
				atlas.addTexture("p" + i, all[i]);
			}
			Assert.isFalse(atlas.canFit(28, 28));
			Assert.isTrue(atlas.evict("p1"));
			Assert.isTrue(atlas.canFit(28, 28));
			Assert.isFalse(atlas.canFit(28, 36));
			atlas.addTexture("again", one);
			var regions = [for (name in atlas.getNames()) atlas.getRegion(name)];
			for (i in 0...regions.length) for (j in 0...i) Assert.isFalse(regions[i].intersects(regions[j]), 'At scale $scale, $i is on $j');
			atlas.dispose();
			one.dispose();
			for (texture in all) texture.dispose();
		}
	}

	/** Packed anew, or left just as it was where that can't be done. */
	public function testCompactingNeverLosesAPicture():Void {
		var compacted = 0;
		for (round in 0...40) {
			var atlas = new DynamicTextureAtlas(null, new DynamicTextureAtlasOptions(64, 64, 1)), colors = new Map<String, Int>();
			for (i in 0...60) {
				var width = 2 + below(16), height = 2 + below(16);
				if (!atlas.canFit(width, height)) continue;
				var color = 0xFF000000 | (i * 4 + 3);
				colors.set("p" + i, i * 4 + 3);
				var added = picture(width, height, color);
				atlas.addTexture("p" + i, added);
				added.dispose();
			}
			if (round % 2 == 0) for (name in atlas.getNames().copy()) if (below(3) == 0) {
				atlas.evict(name);
				colors.remove(name);
			}
			if (atlas.compact()) compacted++;
			for (name => blue in colors) {
				var region = atlas.getRegion(name), wrong = 0;
				for (y in Std.int(region.y)...Std.int(region.bottom)) for (x in Std.int(region.x)...Std.int(region.right))
					if (atlas.texture.data.pixels.get((y * 64 + x) * 4 + 2) != blue) wrong++;
				Assert.equals(0, wrong, 'round $round, $name');
			}
			// And its room is still known
			for (name in atlas.getNames().copy()) Assert.isTrue(atlas.evict(name));
			Assert.equals(0.0, atlas.occupancy);
			atlas.dispose();
		}
		Assert.isTrue(compacted > 10, 'Only $compacted were compacted');
	}

	public function testATreeSaysHowFullItsPagesAre():Void {
		var tree = new TextureTree(null, new TextureTreeOptions(64, 64, 1)), one = picture(62, 30, 0xFFFFFFFF), two = picture(62, 62, 0xFFFFFFFF);
		Assert.equals(0.0, tree.occupancy);
		tree.addTexture("one", one);
		Assert.floatEquals(0.5, tree.occupancy);
		tree.addTexture("two", two);
		Assert.equals(2, tree.pageCount);
		Assert.floatEquals(0.75, tree.occupancy);
		tree.evict("two");
		Assert.equals(1, tree.pageCount);
		Assert.floatEquals(0.5, tree.occupancy);
		tree.dispose();
		one.dispose();
		two.dispose();
	}

	static function picture(width:Int, height:Int, color:Int, scale:Float = 1):Texture {
		var pixels = Bytes.alloc(width * height * 4);
		for (i in 0...width * height) {
			pixels.set(i * 4, color >> 16 & 255);
			pixels.set(i * 4 + 1, color >> 8 & 255);
			pixels.set(i * 4 + 2, color & 255);
			pixels.set(i * 4 + 3, 255);
		}
		return Texture.fromPixels(width, height, pixels, new TextureOptions(scale, false, false));
	}

	/** Room for one with its padding, looked for pixel by pixel. */
	static function hasRoom(taken:Bytes, size:Int, width:Int, height:Int):Bool {
		for (y in 0...size - height + 1) for (x in 0...size - width + 1) {
			var free = true;
			for (row in y...y + height) {
				for (column in x...x + width) if (taken.get(row * size + column) != 0) {
					free = false;
					break;
				}
				if (!free) break;
			}
			if (free) return true;
		}
		return false;
	}

	static function mark(taken:Bytes, size:Int, place:Rectangle, value:Int):Void
		for (y in Std.int(place.y) - 1...Std.int(place.bottom) + 1) for (x in Std.int(place.x) - 1...Std.int(place.right) + 1) taken.set(y * size + x, value);

	static function count(taken:Bytes, size:Int, place:Rectangle):Int {
		var all = 0;
		for (y in Std.int(place.y) - 1...Std.int(place.bottom) + 1) for (x in Std.int(place.x) - 1...Std.int(place.right) + 1) all += taken.get(y * size + x);
		return all;
	}

	function below(n:Int):Int {
		seed = (seed * 1103515245 + 12345) & 0x7FFFFFFF;
		return (seed >> 8) % n;
	}
}
