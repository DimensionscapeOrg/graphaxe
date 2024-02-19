package gx.math;

/**
 * Mutable 2D point value object.
 */
class Point
{
	/** X coordinate. */
	public var x:Float;
	/** Y coordinate. */
	public var y:Float;
	/** Euclidean vector length from the origin. */
	public var length(get, never):Float;

	/**
	 * Creates a new point.
	 *
	 * @param x Initial x coordinate.
	 * @param y Initial y coordinate.
	 */
	public function new(x:Float = 0.0, y:Float = 0.0)
	{
		this.x = x;
		this.y = y;
	}

	/**
	 * Sets both coordinates at once.
	 *
	 * @param x New x coordinate.
	 * @param y New y coordinate.
	 * @return This point for chaining.
	 */
	public function setTo(x:Float, y:Float):Point
	{
		this.x = x;
		this.y = y;
		return this;
	}

	/** Returns a copy of this point. */
	public function clone():Point
	{
		return new Point(x, y);
	}

	/**
	 * Copies coordinates from another point.
	 *
	 * @param other The point to copy from.
	 * @return This point for chaining.
	 */
	public function copyFrom(other:Point):Point
	{
		return setTo(other.x, other.y);
	}

	/**
	 * Adds a delta to this point.
	 *
	 * @param dx Horizontal offset.
	 * @param dy Vertical offset.
	 * @return This point for chaining.
	 */
	public function offset(dx:Float, dy:Float):Point
	{
		x += dx;
		y += dy;
		return this;
	}

	/**
	 * Adds another point to this one.
	 *
	 * @param other The point to add.
	 * @param out Optional output point.
	 * @return The sum in `out` or a new point.
	 */
	public function add(other:Point, ?out:Point):Point
	{
		if (out == null) out = new Point();
		return out.setTo(x + other.x, y + other.y);
	}

	/**
	 * Subtracts another point from this one.
	 *
	 * @param other The point to subtract.
	 * @param out Optional output point.
	 * @return The difference in `out` or a new point.
	 */
	public function subtract(other:Point, ?out:Point):Point
	{
		if (out == null) out = new Point();
		return out.setTo(x - other.x, y - other.y);
	}

	/**
	 * Normalizes the point to the requested length.
	 *
	 * @param thickness Desired vector length after normalization.
	 * @return This point for chaining.
	 */
	public function normalize(thickness:Float = 1.0):Point
	{
		var currentLength = length;
		if (currentLength == 0.0) return this;
		var scale = thickness / currentLength;
		x *= scale;
		y *= scale;
		return this;
	}

	/**
	 * Returns `true` when both coordinates match exactly.
	 *
	 * @param other The point to compare.
	 * @return Whether the points are equal.
	 */
	public function equals(other:Point):Bool
	{
		return other != null && x == other.x && y == other.y;
	}

	private inline function get_length():Float
	{
		return Math.sqrt(x * x + y * y);
	}
}
