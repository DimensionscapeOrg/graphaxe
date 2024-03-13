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
}
