package cases.display;

import gx.display.Sprite;
import gx.math.Matrix;
import utest.Assert;
import utest.Test;

/** Where an object's position, pivot, scale, skew and rotation put it in its parent. */
class LocalMatrixTest extends Test
{
	public function testThePivotLandsOnThePositionHoweverTheObjectIsTurned():Void
	{
		for (rotation in [0.0, 0.7]) for (skew in [[0.0, 0.0], [0.3, 0.0], [0.0, -0.4], [0.3, 0.2]]) for (pivot in [[0.0, 0.0], [8.0, 5.0]])
		{
			var sprite = new Sprite();
			sprite.x = 100;
			sprite.y = 50;
			sprite.scaleX = 2;
			sprite.scaleY = 0.5;
			sprite.skewX = skew[0];
			sprite.skewY = skew[1];
			sprite.rotation = rotation;
			sprite.pivotX = pivot[0];
			sprite.pivotY = pivot[1];

			var placed = sprite.transformationMatrix.transformPoint(pivot[0], pivot[1]);
			var what = 'rotation $rotation, skew $skew, pivot $pivot';
			Assert.floatEquals(100, placed.x, what);
			Assert.floatEquals(50, placed.y, what);
		}
	}

	public function testMovingASkewedObjectMovesItAsFarAsAnyOther():Void
	{
		var sprite = new Sprite();
		sprite.scaleX = 3;
		sprite.skewY = 0.5;
		var before = sprite.transformationMatrix.clone();
		sprite.x += 10;
		sprite.y += 20;
		Assert.floatEquals(before.tx + 10, sprite.transformationMatrix.tx);
		Assert.floatEquals(before.ty + 20, sprite.transformationMatrix.ty);
	}

	public function testAMatrixSetIsTheMatrixKept():Void
	{
		for (matrix in [
			new Matrix(1, 0, 0, 1, 5, 6),
			new Matrix(2, 0, 0, 3, 5, 6),
			new Matrix(-2, 0, 0, 3, 5, 6),
			new Matrix().scale(2, 3).rotate(0.6).concat(new Matrix(1, 0, 0, 1, 4, 5)),
			new Matrix().scale(2, 3).rotate(2.4),
			new Matrix(1, 0.4, 0.3, 1.5, 5, 6),
			new Matrix(0, 1, -1, 0, 5, 6)
		])
		{
			var sprite = new Sprite();
			sprite.transformationMatrix = matrix;
			// Moved away and back, the matrix is made again from the position, scale, skew and rotation taken out of it
			sprite.x += 1;
			sprite.transformationMatrix;
			sprite.x -= 1;
			var kept = sprite.transformationMatrix;
			var what = 'from [${matrix.a}, ${matrix.b}, ${matrix.c}, ${matrix.d}]';
			Assert.floatEquals(matrix.a, kept.a, what);
			Assert.floatEquals(matrix.b, kept.b, what);
			Assert.floatEquals(matrix.c, kept.c, what);
			Assert.floatEquals(matrix.d, kept.d, what);
			Assert.floatEquals(matrix.tx, kept.tx, what);
			Assert.floatEquals(matrix.ty, kept.ty, what);
		}
	}
}
