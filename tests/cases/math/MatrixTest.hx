package cases.math;

import gx.math.Matrix;
import gx.math.Rectangle;
import utest.Assert;
import utest.Test;

class MatrixTest extends Test
{
	public function testTranslateScaleAndTransformPointUseLocalMatrixSpace():Void
	{
		var matrix = new Matrix();
		var point = matrix.scale(2, 3).translate(4, 5).transformPoint(1, 2);

		Assert.floatEquals(2, matrix.a);
		Assert.floatEquals(3, matrix.d);
		Assert.floatEquals(8, matrix.tx);
		Assert.floatEquals(15, matrix.ty);
		Assert.floatEquals(10, point.x);
		Assert.floatEquals(21, point.y);
	}

	public function testConcatAndMultiplyProduceSameCompositeTransform():Void
	{
		var left = new Matrix(1, 2, 3, 4, 5, 6);
		var right = new Matrix(7, 8, 9, 10, 11, 12);
		var concat = left.clone().concat(right);
		var multiplied = Matrix.multiply(left, right);

		Assert.floatEquals(multiplied.a, concat.a);
		Assert.floatEquals(multiplied.b, concat.b);
		Assert.floatEquals(multiplied.c, concat.c);
		Assert.floatEquals(multiplied.d, concat.d);
		Assert.floatEquals(multiplied.tx, concat.tx);
		Assert.floatEquals(multiplied.ty, concat.ty);
	}

	public function testInvertAndTransformBoundsHandleSingularAndRegularMatrices():Void
	{
		var singular = new Matrix(0, 0, 0, 0, 5, 6).invert();
		var regular = new Matrix().scale(2, 3).translate(4, 5);
		var inverse = regular.clone().invert();
		var roundTrip = Matrix.multiply(regular, inverse);
		var bounds = regular.transformBounds(new Rectangle(1, 2, 3, 4));

		Assert.floatEquals(1, singular.a);
		Assert.floatEquals(0, singular.b);
		Assert.floatEquals(0, singular.c);
		Assert.floatEquals(1, singular.d);
		Assert.floatEquals(0, singular.tx);
		Assert.floatEquals(0, singular.ty);

		Assert.floatEquals(1, roundTrip.a);
		Assert.floatEquals(0, roundTrip.b);
		Assert.floatEquals(0, roundTrip.c);
		Assert.floatEquals(1, roundTrip.d);
		Assert.floatEquals(0, roundTrip.tx);
		Assert.floatEquals(0, roundTrip.ty);

		Assert.floatEquals(10, bounds.x);
		Assert.floatEquals(21, bounds.y);
		Assert.floatEquals(6, bounds.width);
		Assert.floatEquals(12, bounds.height);
	}
}
