package cases.math;

import gx.math.Point;
import utest.Assert;
import utest.Test;

class PointTest extends Test
{
	public function testPointArithmeticUsesOutParameterWithoutMutatingInputs():Void
	{
		var point = new Point(3, 4);
		var other = new Point(1, 2);
		var out = new Point();
		var sum = point.add(other, out);
		var difference = point.subtract(other);

		Assert.isTrue(sum == out);
		Assert.floatEquals(4, sum.x);
		Assert.floatEquals(6, sum.y);
		Assert.floatEquals(2, difference.x);
		Assert.floatEquals(2, difference.y);
		Assert.floatEquals(3, point.x);
		Assert.floatEquals(4, point.y);
	}

	public function testNormalizationCopyAndEqualityBehaveAsExpected():Void
	{
		var point = new Point(3, 4);
		var zero = new Point();
		var copy = new Point().copyFrom(point);

		Assert.floatEquals(5, point.length);
		Assert.isTrue(point.normalize(10) == point);
		Assert.floatEquals(6, point.x);
		Assert.floatEquals(8, point.y);
		Assert.floatEquals(10, point.length);
		Assert.isTrue(zero.normalize(5) == zero);
		Assert.floatEquals(0, zero.x);
		Assert.floatEquals(0, zero.y);

		Assert.isTrue(copy.equals(new Point(3, 4)));
		Assert.isTrue(copy.setTo(1, 2).offset(3, 4) == copy);
		Assert.isTrue(copy.equals(new Point(4, 6)));
	}

	public function testEqualsNeedsBothCoordinates():Void
	{
		var point = new Point(1, 2);
		Assert.isTrue(point.equals(new Point(1, 2)));
		Assert.isFalse(point.equals(new Point(1, 3)));
		Assert.isFalse(point.equals(new Point(3, 2)));
		Assert.isFalse(point.equals(null));
	}
}
