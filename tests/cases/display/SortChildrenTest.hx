package cases.display;

import gx.display.CacheMode;
import gx.display.DisplayObject;
import gx.display.Quad;
import gx.display.Sprite;
import utest.Assert;
import utest.Test;

/** `sortChildren`: in order, with equals kept as they were, and cheap for a list that is nearly in order. */
@:access(gx.display.DisplayObjectContainer)
class SortChildrenTest extends Test {
	var seed = 1;
	var compared = 0;

	public function testAnyListIsSortedAndEqualsKeepTheirOrder():Void {
		for (run in 0...300) {
			seed = run + 1;
			var count = next() % 60, range = 1 + next() % 40, sprite = list([for (_ in 0...count) next() % range]);
			check(sprite, 'run $run');
		}
		// In order, in the opposite order, all the same, and too far out of order to be moved one by one
		check(list([for (i in 0...500) i]), "in order");
		check(list([for (i in 0...500) 500 - i]), "backwards");
		check(list([for (_ in 0...500) 7]), "all the same");
		check(list([for (i in 0...2000) (i * 7919) % 2003]), "shuffled");
	}

	public function testAListNearlyInOrderIsCheap():Void {
		var sprite = list([for (i in 0...1000) i * 2]);
		// Somebody takes a step past two others, down and then up
		sprite.getChildAt(500).y = 1005;
		check(sprite, "a step down");
		Assert.isTrue(compared < 1020, 'It compared $compared times');
		sprite.getChildAt(502).y = 999;
		check(sprite, "a step up");
		Assert.isTrue(compared < 1020, 'It compared $compared times');
		// Forty come in at the end that belong all over
		for (i in 0...40) add(sprite, (i * 397) % 2000);
		check(sprite, "forty more");
		Assert.isTrue(compared < 2000, 'It compared $compared times');
		// One goes from the top to the bottom
		sprite.getChildAt(0).y = 5000;
		check(sprite, "top to bottom");
		Assert.isTrue(compared < 3 * 1040, 'It compared $compared times');
	}

	public function testOneInOrderChangesNothing():Void {
		var sprite = list([1, 2, 2, 3]);
		sprite.cacheMode = CacheMode.SOURCE;
		sprite._sourceCacheDirty = false;
		sprite.sortChildren(byY);
		Assert.isFalse(sprite._sourceCacheDirty);
		sprite.getChildAt(3).y = 0;
		sprite._sourceCacheDirty = false;
		sprite.sortChildren(byY);
		Assert.isTrue(sprite._sourceCacheDirty);
		sprite.sortChildren(null);
		new Sprite().sortChildren(byY);
		sprite.dispose();
	}

	/** Sorts it, and compares with a sort that is known to be right. */
	function check(sprite:Sprite, what:String):Void {
		var expected = sprite.getChildren();
		// By insertion, which keeps equals in order
		for (i in 1...expected.length) {
			var child = expected[i], at = i;
			while (at > 0 && expected[at - 1].y > child.y) {
				expected[at] = expected[at - 1];
				at--;
			}
			expected[at] = child;
		}
		compared = 0;
		sprite.sortChildren(byY);
		var same = sprite.numChildren == expected.length;
		for (i in 0...expected.length) if (sprite.getChildAt(i) != expected[i]) same = false;
		Assert.isTrue(same, '$what: ${[for (i in 0...sprite.numChildren) sprite.getChildAt(i).y].join(" ")}');
	}

	function byY(a:DisplayObject, b:DisplayObject):Int {
		compared++;
		return a.y < b.y ? -1 : a.y > b.y ? 1 : 0;
	}

	function list(ys:Array<Float>):Sprite {
		var sprite = new Sprite();
		for (y in ys) add(sprite, y);
		return sprite;
	}

	function add(sprite:Sprite, y:Float):Void sprite.addChild(new Quad(1, 1)).y = y;

	function next():Int {
		seed = (seed * 1103515245 + 12345) & 0x7FFFFFFF;
		return seed >> 8;
	}
}
