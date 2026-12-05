package cases.textures;

import gx.math.Rectangle;
import gx.textures._internal.ShelfAtlasPacker;
import support.Lot;
import utest.Assert;
import utest.Test;

/** Room on a page: what is given out never overlaps, stays on the page, and can be had again once it is given back. */
class ShelfAtlasPackerTest extends Test {
	public function testWhatCannotBeOnAPage():Void {
		for (padding in [0, 2]) {
			var packer = new ShelfAtlasPacker(32, 24), widest = 32 - padding * 2, highest = 24 - padding * 2;
			for (size in [[0, 4], [4, 0], [-1, 4], [4, -1], [widest + 1, 4], [4, highest + 1], [widest + 1, highest + 1]]) {
				Assert.isFalse(packer.canFit(size[0], size[1], padding), '$size, $padding');
				Assert.isNull(packer.reserve(size[0], size[1], padding), '$size, $padding');
			}
			Assert.isFalse(packer.canFit(4, 4, -1));
			Assert.isNull(packer.reserve(4, 4, -1));
			// None of that took any room
			Assert.isTrue(packer.canFit(widest, highest, padding));
			var all = packer.reserve(widest, highest, padding);
			Assert.isTrue(all.x == padding && all.y == padding && all.width == widest && all.height == highest);
			Assert.isFalse(packer.canFit(1, 1, 0));
			Assert.isNull(packer.reserve(1, 1, 0));
		}
	}

	public function testExactlyFull():Void {
		for (padding in [0, 1]) {
			var packer = new ShelfAtlasPacker(40, 30), had = [for (_ in 0...12) packer.reserve(10 - padding * 2, 10 - padding * 2, padding)];
			apart(had, padding, 40, 30);
			Assert.isNull(packer.reserve(1, 1, 0));
			packer.reset();
			Assert.isTrue(packer.canFit(40, 30, 0));
			apart([for (_ in 0...12) packer.reserve(10 - padding * 2, 10 - padding * 2, padding)], padding, 40, 30);
		}
	}

	public function testRowsAsHighAsTheirHighest():Void {
		var packer = new ShelfAtlasPacker(20, 20), had = [for (size in [[10, 4], [10, 9], [10, 11], [10, 3]]) packer.reserve(size[0], size[1], 0)];
		apart(had, 0, 20, 20);
	}

	/** Nothing is given back for what never was on the page. */
	public function testGivingBackWhatIsNot():Void {
		var packer = new ShelfAtlasPacker(16, 16);
		Assert.notNull(packer.reserve(16, 16, 0));
		for (bad in [null, new Rectangle(0, 0, 0, 4), new Rectangle(0, 0, 4, 0), new Rectangle(0, 0, -4, 4), new Rectangle(0, 0, 4, -4), new Rectangle(-1, 0, 4, 4), new Rectangle(0, -1, 4, 4), new Rectangle(13, 0, 4, 4), new Rectangle(0, 13, 4, 4)]) {
			Assert.isFalse(packer.release(bad, 0), '$bad');
			Assert.isFalse(packer.canFit(1, 1, 0), '$bad');
		}
		// Its padding would be off the page
		Assert.isFalse(packer.release(new Rectangle(0, 4, 4, 4), 1));
		Assert.isFalse(packer.release(new Rectangle(4, 0, 4, 4), 1));
		Assert.isFalse(packer.release(new Rectangle(12, 4, 4, 4), 1));
		Assert.isFalse(packer.release(new Rectangle(4, 12, 4, 4), 1));
		Assert.isTrue(packer.release(new Rectangle(1, 1, 14, 14), 1));
		Assert.notNull(packer.reserve(16, 16, 0));
	}

	/** Small things go where only small things can, so that there is still room for a large one. */
	public function testTheTightestHoleFirst():Void {
		for (smallFirst in [true, false]) {
			var packer = new ShelfAtlasPacker(40, 40), large = packer.reserve(20, 20, 0), between = packer.reserve(10, 40, 0), small = packer.reserve(10, 10, 0);
			apart([large, between, small], 0, 40, 40);
			// What is left of the page is taken
			while (packer.reserve(1, 1, 0) != null) {}
			for (hole in (smallFirst ? [small, large] : [large, small])) Assert.isTrue(packer.release(hole, 0));
			var one = packer.reserve(10, 10, 0), other = packer.reserve(20, 20, 0);
			Assert.notNull(other, "the small one took the large one's place");
			if (other != null) apart([between, one, other], 0, 40, 40);
		}
	}

	/** Holes next to each other are one, whichever way they lie and whichever was made first. */
	public function testHolesJoin():Void {
		for (order in [[0, 1, 2, 3], [3, 2, 1, 0], [1, 0, 3, 2], [2, 0, 1, 3], [0, 3, 1, 2], [3, 1, 0, 2]]) {
			var packer = new ShelfAtlasPacker(20, 20), had = [for (_ in 0...4) packer.reserve(8, 8, 1)];
			apart(had, 1, 20, 20);
			for (i in order) Assert.isTrue(packer.release(had[i], 1));
			Assert.isTrue(packer.canFit(18, 18, 1), '$order');
			Assert.notNull(packer.reserve(18, 18, 1), '$order');
		}
		// Two halves
		for (tall in [false, true]) for (backwards in [false, true]) {
			var packer = new ShelfAtlasPacker(20, 20), had = [for (_ in 0...2) tall ? packer.reserve(10, 20, 0) : packer.reserve(20, 10, 0)];
			if (backwards) had.reverse();
			for (one in had) packer.release(one, 0);
			Assert.notNull(packer.reserve(20, 20, 0), 'tall $tall, backwards $backwards');
		}
	}

	/** What is over of a hole is still room. */
	public function testWhatIsLeftOfAHole():Void {
		var packer = new ShelfAtlasPacker(20, 20), all = packer.reserve(20, 20, 0);
		packer.release(all, 0);
		var had = [packer.reserve(12, 8, 0), packer.reserve(8, 8, 0), packer.reserve(20, 12, 0)];
		apart(had, 0, 20, 20);
		Assert.isFalse(packer.canFit(1, 1, 0));
		// Given back twice it is still there only once
		packer.release(had[0], 0);
		packer.release(had[0], 0);
		packer.release(new Rectangle(had[0].x + 2, had[0].y + 2, 4, 4), 0);
		var again = packer.reserve(12, 8, 0);
		apart([again, had[1], had[2]], 0, 20, 20);
		Assert.isNull(packer.reserve(1, 1, 0));
	}

	/** Whatever comes and goes, `canFit` says what `reserve` then does, and an empty page is a whole one again. */
	public function testComingAndGoing():Void {
		for (round in 0...40) {
			var lot = new Lot(round + 1), padding = lot.below(3), packer = new ShelfAtlasPacker(64, 48), had:Array<Rectangle> = [];
			for (step in 0...60) {
				if (had.length > 0 && lot.chance(3)) Assert.isTrue(packer.release(had.splice(lot.below(had.length), 1)[0], padding));
				else {
					var width = 1 + lot.below(20), height = 1 + lot.below(16), fits = packer.canFit(width, height, padding), one = packer.reserve(width, height, padding);
					Assert.equals(fits, one != null, 'round $round, step $step');
					if (one == null) continue;
					Assert.isTrue(one.width == width && one.height == height);
					had.push(one);
				}
				if (!apart(had, padding, 64, 48, 'round $round, step $step')) return;
			}
		}
	}

	static function apart(all:Array<Rectangle>, padding:Int, width:Int, height:Int, said:String = ""):Bool {
		var taken = [for (_ in 0...width * height) false], wrong:Null<String> = null;
		for (one in all) {
			if (one == null) wrong = "there was no room";
			else if (one.x < padding || one.y < padding || one.right > width - padding || one.bottom > height - padding) wrong = '$one is off the page';
			if (wrong != null) break;
			for (y in Std.int(one.y) - padding...Std.int(one.bottom) + padding) for (x in Std.int(one.x) - padding...Std.int(one.right) + padding) {
				if (taken[y * width + x]) wrong = 'two at $x, $y';
				taken[y * width + x] = true;
			}
		}
		Assert.isNull(wrong, '$said: $wrong');
		return wrong == null;
	}
}
