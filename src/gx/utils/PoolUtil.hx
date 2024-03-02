package gx.utils;

import lime.utils.ObjectPool;
import gx.math.Matrix;
import gx.math.Point;
import gx.math.Rectangle;
import gx.math.Vector3D;

/**
 * Shared object-pool helpers for common math value types.
 */
class PoolUtil
{
	private static var matrixPool = new ObjectPool(function() return new Matrix(), function(matrix)
	{
		matrix.identity();
	});
	private static var pointPool = new ObjectPool(function() return new Point(), function(point)
	{
		point.setTo(0.0, 0.0);
	});
	private static var rectanglePool = new ObjectPool(function() return new Rectangle(), function(rect)
	{
		rect.setTo(0.0, 0.0, 0.0, 0.0);
	});
	private static var vector3DPool = new ObjectPool(function() return new Vector3D(), function(vector)
	{
		vector.setTo(0.0, 0.0, 0.0, 0.0);
	});

	/**
	 * Borrows a pooled point initialized to the supplied coordinates.
	 *
	 * @param x Initial x value.
	 * @param y Initial y value.
	 * @return A pooled point instance.
	 */
	public static function getPoint(x:Float = 0.0, y:Float = 0.0):Point
	{
		return pointPool.get().setTo(x, y);
	}

	/**
	 * Returns a point to the shared pool.
	 *
	 * @param point The point to release.
	 */
	public static function putPoint(point:Point):Void
	{
		pointPool.release(point);
	}

	/**
	 * Borrows a pooled rectangle initialized to the supplied bounds.
	 *
	 * @param x Initial x value.
	 * @param y Initial y value.
	 * @param width Initial width.
	 * @param height Initial height.
	 * @return A pooled rectangle instance.
	 */
	public static function getRectangle(x:Float = 0.0, y:Float = 0.0, width:Float = 0.0, height:Float = 0.0):Rectangle
	{
		return rectanglePool.get().setTo(x, y, width, height);
	}

	/**
	 * Returns a rectangle to the shared pool.
	 *
	 * @param rectangle The rectangle to release.
	 */
	public static function putRectangle(rectangle:Rectangle):Void
	{
		rectanglePool.release(rectangle);
	}

	/**
	 * Borrows a pooled matrix initialized to the supplied transform.
	 *
	 * @param a Matrix `a` coefficient.
	 * @param b Matrix `b` coefficient.
	 * @param c Matrix `c` coefficient.
	 * @param d Matrix `d` coefficient.
	 * @param tx Matrix translation x.
	 * @param ty Matrix translation y.
	 * @return A pooled matrix instance.
	 */
	public static function getMatrix(a:Float = 1.0, b:Float = 0.0, c:Float = 0.0, d:Float = 1.0, tx:Float = 0.0, ty:Float = 0.0):Matrix
	{
		return matrixPool.get().setTo(a, b, c, d, tx, ty);
	}

	/**
	 * Returns a matrix to the shared pool.
	 *
	 * @param matrix The matrix to release.
	 */
	public static function putMatrix(matrix:Matrix):Void
	{
		matrixPool.release(matrix);
	}

	/**
	 * Borrows a pooled 3D vector initialized to the supplied components.
	 *
	 * @param x Initial x value.
	 * @param y Initial y value.
	 * @param z Initial z value.
	 * @param w Initial w value.
	 * @return A pooled vector instance.
	 */
	public static function getVector3D(x:Float = 0.0, y:Float = 0.0, z:Float = 0.0, w:Float = 0.0):Vector3D
	{
		return vector3DPool.get().setTo(x, y, z, w);
	}

	/**
	 * Returns a vector to the shared pool.
	 *
	 * @param vector The vector to release.
	 */
	public static function putVector3D(vector:Vector3D):Void
	{
		vector3DPool.release(vector);
	}
}
