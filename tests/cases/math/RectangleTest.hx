package cases.math;

import gx.math.Rectangle;
import utest.Assert;
import utest.Test;

class RectangleTest extends Test
{
	public function testContainsIntersectionAndUnionRespectEdgeCases():Void
	{
		var rect = new Rectangle(10, 20, 30, 40);
		var overlap = new Rectangle(25, 30, 20, 20);
		var touching = new Rectangle(40, 20, 10, 10);
		var other = new Rectangle(0, 10, 15, 15);
		var intersection = rect.intersection(overlap);
		var noIntersection = rect.intersection(new Rectangle(100, 100, 5, 5));
		var union = rect.union(other);

		Assert.isTrue(rect.contains(10, 20));
		Assert.isTrue(rect.contains(40, 60));
		Assert.isFalse(rect.intersects(touching));

		Assert.floatEquals(25, intersection.x);
		Assert.floatEquals(30, intersection.y);
		Assert.floatEquals(15, intersection.width);
		Assert.floatEquals(20, intersection.height);

		Assert.floatEquals(0, noIntersection.x);
		Assert.floatEquals(0, noIntersection.y);
		Assert.floatEquals(0, noIntersection.width);
		Assert.floatEquals(0, noIntersection.height);

		Assert.floatEquals(0, union.x);
		Assert.floatEquals(10, union.y);
		Assert.floatEquals(40, union.width);
		Assert.floatEquals(50, union.height);
	}

	public function testAliasesCloneInflateAndOffsetMutateAsExpected():Void
	{
		var rect = new Rectangle(10, 20, 30, 40);

		rect.left = 5;
		rect.top = 10;
		rect.inflate(5, 10);
		rect.offset(2, 3);

		var clone = rect.clone();
		clone.width = 1;

		Assert.floatEquals(2, rect.x);
		Assert.floatEquals(3, rect.y);
		Assert.floatEquals(45, rect.width);
		Assert.floatEquals(70, rect.height);
		Assert.floatEquals(47, rect.right);
		Assert.floatEquals(73, rect.bottom);
		Assert.isTrue(rect.equals(new Rectangle(2, 3, 45, 70)));
		Assert.isFalse(rect.equals(clone));
	}

	public function testContainsNeedsEverySide():Void
	{
		var rect = new Rectangle(10, 20, 30, 40);
		Assert.isTrue(rect.contains(20, 30));
		Assert.isFalse(rect.contains(9, 30));
		Assert.isFalse(rect.contains(41, 30));
		Assert.isFalse(rect.contains(20, 19));
		Assert.isFalse(rect.contains(20, 61));
	}

	public function testContainsRectNeedsEverySideAndEdgesMayTouch():Void
	{
		var rect = new Rectangle(10, 20, 30, 40);
		Assert.isTrue(rect.containsRect(new Rectangle(10, 20, 30, 40)));
		Assert.isFalse(rect.containsRect(new Rectangle(9, 20, 30, 40)));
		Assert.isFalse(rect.containsRect(new Rectangle(10, 19, 30, 40)));
		Assert.isFalse(rect.containsRect(new Rectangle(10, 20, 31, 40)));
		Assert.isFalse(rect.containsRect(new Rectangle(10, 20, 30, 41)));
	}

	public function testIntersectionIsTheSameEitherWayRound():Void
	{
		// Each rectangle has the inner edge on one side of each axis, then the other way round
		var a = new Rectangle(0, 10, 20, 20);
		var b = new Rectangle(5, 0, 5, 25);
		var expected = new Rectangle(5, 10, 5, 15);
		Assert.isTrue(a.intersection(b).equals(expected));
		Assert.isTrue(b.intersection(a).equals(expected));

		// Beside each other in one direction only is no overlap, and neither is an edge they share
		for (apart in [new Rectangle(30, 10, 5, 5), new Rectangle(0, 40, 5, 5), new Rectangle(20, 10, 5, 5), new Rectangle(0, 30, 5, 5)])
		{
			Assert.isTrue(a.intersection(apart).equals(new Rectangle()));
			Assert.isFalse(a.intersects(apart));
		}
	}

	public function testUnionIsTheSameEitherWayRound():Void
	{
		var a = new Rectangle(0, 10, 20, 20);
		var b = new Rectangle(5, 0, 5, 40);
		var expected = new Rectangle(0, 0, 20, 40);
		Assert.isTrue(a.union(b).equals(expected));
		Assert.isTrue(b.union(a).equals(expected));
	}

	public function testResultsGoIntoTheRectangleGiven():Void
	{
		var a = new Rectangle(0, 0, 10, 10);
		var out = new Rectangle(1, 2, 3, 4);
		Assert.isTrue(a.intersection(new Rectangle(5, 5, 10, 10), out) == out);
		Assert.isTrue(out.equals(new Rectangle(5, 5, 5, 5)));
		Assert.isTrue(a.union(new Rectangle(5, 5, 10, 10), out) == out);
		Assert.isTrue(out.equals(new Rectangle(0, 0, 15, 15)));
	}

	public function testEqualsNeedsEveryField():Void
	{
		var rect = new Rectangle(1, 2, 3, 4);
		Assert.isTrue(rect.equals(new Rectangle(1, 2, 3, 4)));
		Assert.isFalse(rect.equals(null));
		Assert.isFalse(rect.equals(new Rectangle(0, 2, 3, 4)));
		Assert.isFalse(rect.equals(new Rectangle(1, 0, 3, 4)));
		Assert.isFalse(rect.equals(new Rectangle(1, 2, 0, 4)));
		Assert.isFalse(rect.equals(new Rectangle(1, 2, 3, 0)));
	}
}
