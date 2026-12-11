package gx.math;

/**
 * Mutable 2D affine transform matrix.
 */
class Matrix
{
	/** Horizontal scale / rotation coefficient. */
	public var a:Float;
	/** Vertical shear / rotation coefficient. */
	public var b:Float;
	/** Horizontal shear / rotation coefficient. */
	public var c:Float;
	/** Vertical scale / rotation coefficient. */
	public var d:Float;
	/** Translation x component. */
	public var tx:Float;
	/** Translation y component. */
	public var ty:Float;

	/**
	 * Creates a new affine transform matrix.
	 *
	 * @param a Matrix `a` coefficient.
	 * @param b Matrix `b` coefficient.
	 * @param c Matrix `c` coefficient.
	 * @param d Matrix `d` coefficient.
	 * @param tx Translation x component.
	 * @param ty Translation y component.
	 */
	public function new(a:Float = 1.0, b:Float = 0.0, c:Float = 0.0, d:Float = 1.0, tx:Float = 0.0, ty:Float = 0.0)
	{
		setTo(a, b, c, d, tx, ty);
	}

	/**
	 * Resets the matrix to identity.
	 *
	 * @return This matrix for chaining.
	 */
	public function identity():Matrix
	{
		return setTo(1.0, 0.0, 0.0, 1.0, 0.0, 0.0);
	}

	/**
	 * Sets all coefficients at once.
	 *
	 * @param a Matrix `a` coefficient.
	 * @param b Matrix `b` coefficient.
	 * @param c Matrix `c` coefficient.
	 * @param d Matrix `d` coefficient.
	 * @param tx Translation x component.
	 * @param ty Translation y component.
	 * @return This matrix for chaining.
	 */
	public function setTo(a:Float, b:Float, c:Float, d:Float, tx:Float, ty:Float):Matrix
	{
		this.a = a;
		this.b = b;
		this.c = c;
		this.d = d;
		this.tx = tx;
		this.ty = ty;
		return this;
	}

	/**
	 * Copies all coefficients from another matrix.
	 *
	 * @param matrix The matrix to copy from.
	 * @return This matrix for chaining.
	 */
	public function copyFrom(matrix:Matrix):Matrix
	{
		return setTo(matrix.a, matrix.b, matrix.c, matrix.d, matrix.tx, matrix.ty);
	}

	/** Returns a copy of this matrix. */
	public function clone():Matrix
	{
		return new Matrix(a, b, c, d, tx, ty);
	}

	/**
	 * Applies a translation in local matrix space.
	 *
	 * @param dx Horizontal translation.
	 * @param dy Vertical translation.
	 * @return This matrix for chaining.
	 */
	public function translate(dx:Float, dy:Float):Matrix
	{
		tx += a * dx + c * dy;
		ty += b * dx + d * dy;
		return this;
	}

	/**
	 * Applies a scale in local matrix space.
	 *
	 * @param scaleX Horizontal scale factor.
	 * @param scaleY Vertical scale factor.
	 * @return This matrix for chaining.
	 */
	public function scale(scaleX:Float, scaleY:Float):Matrix
	{
		a *= scaleX;
		b *= scaleX;
		c *= scaleY;
		d *= scaleY;
		return this;
	}

	/**
	 * Turns everything the matrix places about the origin it places it in, `tx` and `ty` with it. Unlike `translate` and
	 * `scale`, this comes after what the matrix already does, not before.
	 *
	 * @param angle Rotation in radians.
	 * @return This matrix for chaining.
	 */
	public function rotate(angle:Float):Matrix
	{
		if (angle == 0.0) return this;

		var cos = Math.cos(angle);
		var sin = Math.sin(angle);
		var a1 = a * cos - b * sin;
		var b1 = a * sin + b * cos;
		var c1 = c * cos - d * sin;
		var d1 = c * sin + d * cos;
		var tx1 = tx * cos - ty * sin;
		var ty1 = tx * sin + ty * cos;
		return setTo(a1, b1, c1, d1, tx1, ty1);
	}

	/**
	 * Concatenates this matrix with another matrix on the right: a point goes through `right` first, and then through what
	 * this matrix was.
	 *
	 * @param right The right-hand transform, applied before this matrix.
	 * @return This matrix for chaining.
	 */
	public function concat(right:Matrix):Matrix
	{
		var a1 = a * right.a + c * right.b;
		var b1 = b * right.a + d * right.b;
		var c1 = a * right.c + c * right.d;
		var d1 = b * right.c + d * right.d;
		var tx1 = a * right.tx + c * right.ty + tx;
		var ty1 = b * right.tx + d * right.ty + ty;
		return setTo(a1, b1, c1, d1, tx1, ty1);
	}

	/**
	 * Inverts the matrix in place.
	 *
	 * Singular matrices are reset to identity.
	 *
	 * @return This matrix for chaining.
	 */
	public function invert():Matrix
	{
		var determinant = a * d - b * c;
		if (determinant == 0.0)
		{
			return identity();
		}

		var invDet = 1.0 / determinant;
		var a1 = d * invDet;
		var b1 = -b * invDet;
		var c1 = -c * invDet;
		var d1 = a * invDet;
		var tx1 = -(a1 * tx + c1 * ty);
		var ty1 = -(b1 * tx + d1 * ty);
		return setTo(a1, b1, c1, d1, tx1, ty1);
	}

	/**
	 * Transforms a point by the matrix.
	 *
	 * @param x Source x coordinate.
	 * @param y Source y coordinate.
	 * @param out Optional output point.
	 * @return The transformed point in `out` or a new point.
	 */
	public function transformPoint(x:Float, y:Float, ?out:Point):Point
	{
		if (out == null) out = new Point();
		out.x = a * x + c * y + tx;
		out.y = b * x + d * y + ty;
		return out;
	}

	/**
	 * Transforms an axis-aligned rectangle and returns the bounds of the result.
	 *
	 * @param rect The rectangle to transform.
	 * @param out Optional output rectangle.
	 * @return The transformed bounds in `out` or a new rectangle.
	 */
	public function transformBounds(rect:Rectangle, ?out:Rectangle):Rectangle
	{
		if (out == null) out = new Rectangle();
		if (rect == null) return out.setTo(0.0, 0.0, 0.0, 0.0);

		var left = rect.x;
		var top = rect.y;
		var right = rect.right;
		var bottom = rect.bottom;

		var topLeftX = a * left + c * top + tx;
		var topLeftY = b * left + d * top + ty;
		var topRightX = a * right + c * top + tx;
		var topRightY = b * right + d * top + ty;
		var bottomRightX = a * right + c * bottom + tx;
		var bottomRightY = b * right + d * bottom + ty;
		var bottomLeftX = a * left + c * bottom + tx;
		var bottomLeftY = b * left + d * bottom + ty;

		var minX = Math.min(Math.min(topLeftX, topRightX), Math.min(bottomRightX, bottomLeftX));
		var minY = Math.min(Math.min(topLeftY, topRightY), Math.min(bottomRightY, bottomLeftY));
		var maxX = Math.max(Math.max(topLeftX, topRightX), Math.max(bottomRightX, bottomLeftX));
		var maxY = Math.max(Math.max(topLeftY, topRightY), Math.max(bottomRightY, bottomLeftY));
		return out.setTo(minX, minY, maxX - minX, maxY - minY);
	}

	/**
	 * Multiplies two matrices and writes the result to `out`.
	 *
	 * @param left The left-hand matrix.
	 * @param right The right-hand matrix.
	 * @param out Optional output matrix.
	 * @return The multiplied matrix in `out` or a new matrix.
	 */
	public static function multiply(left:Matrix, right:Matrix, ?out:Matrix):Matrix
	{
		if (out == null) out = new Matrix();
		return out.setTo(
			left.a * right.a + left.c * right.b,
			left.b * right.a + left.d * right.b,
			left.a * right.c + left.c * right.d,
			left.b * right.c + left.d * right.d,
			left.a * right.tx + left.c * right.ty + left.tx,
			left.b * right.tx + left.d * right.ty + left.ty
		);
	}
}
