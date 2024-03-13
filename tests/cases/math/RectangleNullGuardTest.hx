package cases.math;

import gx.math.Rectangle;
import utest.Assert;
import utest.Test;

/**
 * Regression coverage for the gx.math.Rectangle.intersection null guard.
 *
 * intersection() lacked the null guard its sibling methods (containsRect/union)
 * have and dereferenced a null argument, NPE-ing. The fix returns the empty
 * rectangle on null, matching the result it already returns for non-overlapping
 * rectangles.
 */
class RectangleNullGuardTest extends Test
{
	public function testIntersectionWithNullReturnsEmpty():Void
	{
		var r = new Rectangle(0.0, 0.0, 10.0, 10.0);
		var result = r.intersection(null); // must not throw
		Assert.notNull(result);
		Assert.floatEquals(0.0, result.width);
		Assert.floatEquals(0.0, result.height);
	}

	public function testUnionWithNullReturnsCopy():Void
	{
		var r = new Rectangle(2.0, 3.0, 10.0, 12.0);
		var result = r.union(null); // already guarded: copy of this
		Assert.notNull(result);
		Assert.floatEquals(2.0, result.x);
		Assert.floatEquals(3.0, result.y);
		Assert.floatEquals(10.0, result.width);
		Assert.floatEquals(12.0, result.height);
	}
}
