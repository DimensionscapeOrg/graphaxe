package cases.utils;

import gx.math.Matrix;
import gx.math.Point;
import gx.math.Rectangle;
import gx.math.Vector3D;
import gx.utils.Earcut;
import gx.utils.PoolUtil;
import utest.Assert;
import utest.Test;

class GeometryHelpersTest extends Test
{
	public function testEarcutTriangulatesSimpleAndHoledPolygons():Void
	{
		var square = Earcut.earcut([
			0.0, 0.0,
			10.0, 0.0,
			10.0, 10.0,
			0.0, 10.0
		]);
		var holed = Earcut.earcut([
			0.0, 0.0,
			10.0, 0.0,
			10.0, 10.0,
			0.0, 10.0,
			3.0, 3.0,
			7.0, 3.0,
			7.0, 7.0,
			3.0, 7.0
		], [4]);

		Assert.equals(6, square.length);
		Assert.same([0, 1, 2, 3], uniqueSorted(square));

		for (index in square)
		{
			Assert.isTrue(index >= 0 && index < 4);
		}

		Assert.equals(24, holed.length);
		Assert.same([0, 1, 2, 3, 4, 5, 6, 7], uniqueSorted(holed));

		for (index in holed)
		{
			Assert.isTrue(index >= 0 && index < 8);
		}
	}

	public function testPoolUtilReusesAndResetsSharedValueObjects():Void
	{
		var point = PoolUtil.getPoint(4, 5);
		var rectangle = PoolUtil.getRectangle(1, 2, 3, 4);
		var matrix = PoolUtil.getMatrix(2, 3, 4, 5, 6, 7);
		var vector = PoolUtil.getVector3D(8, 9, 10, 11);

		PoolUtil.putPoint(point);
		PoolUtil.putRectangle(rectangle);
		PoolUtil.putMatrix(matrix);
		PoolUtil.putVector3D(vector);

		var reusedPoint:Point = PoolUtil.getPoint();
		var reusedRectangle:Rectangle = PoolUtil.getRectangle();
		var reusedMatrix:Matrix = PoolUtil.getMatrix();
		var reusedVector:Vector3D = PoolUtil.getVector3D();

		Assert.isTrue(reusedPoint == point);
		Assert.floatEquals(0, reusedPoint.x);
		Assert.floatEquals(0, reusedPoint.y);

		Assert.isTrue(reusedRectangle == rectangle);
		Assert.floatEquals(0, reusedRectangle.x);
		Assert.floatEquals(0, reusedRectangle.y);
		Assert.floatEquals(0, reusedRectangle.width);
		Assert.floatEquals(0, reusedRectangle.height);

		Assert.isTrue(reusedMatrix == matrix);
		Assert.floatEquals(1, reusedMatrix.a);
		Assert.floatEquals(0, reusedMatrix.b);
		Assert.floatEquals(0, reusedMatrix.c);
		Assert.floatEquals(1, reusedMatrix.d);
		Assert.floatEquals(0, reusedMatrix.tx);
		Assert.floatEquals(0, reusedMatrix.ty);

		Assert.isTrue(reusedVector == vector);
		Assert.floatEquals(0, reusedVector.x);
		Assert.floatEquals(0, reusedVector.y);
		Assert.floatEquals(0, reusedVector.z);
		Assert.floatEquals(0, reusedVector.w);

		PoolUtil.putPoint(reusedPoint);
		PoolUtil.putRectangle(reusedRectangle);
		PoolUtil.putMatrix(reusedMatrix);
		PoolUtil.putVector3D(reusedVector);
	}

	private static function uniqueSorted(values:Array<Int>):Array<Int>
	{
		var seen = new Map<Int, Bool>();
		var result:Array<Int> = [];

		for (value in values)
		{
			if (!seen.exists(value))
			{
				seen.set(value, true);
				result.push(value);
			}
		}

		result.sort(function(left:Int, right:Int):Int
		{
			return left - right;
		});
		return result;
	}
}
