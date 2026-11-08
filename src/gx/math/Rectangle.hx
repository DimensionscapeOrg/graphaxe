package gx.math;

/**
 * Mutable axis-aligned rectangle value object.
 */
class Rectangle
{
	/** Left edge. */
	public var x:Float;
	/** Top edge. */
	public var y:Float;
	/** Rectangle width. */
	public var width:Float;
	/** Rectangle height. */
	public var height:Float;

	/** Alias for `x`. */
	public var left(get, set):Float;
	/** Alias for `y`. */
	public var top(get, set):Float;
	/** Right edge (`x + width`). */
	public var right(get, never):Float;
	/** Bottom edge (`y + height`). */
	public var bottom(get, never):Float;

	/**
	 * Creates a new rectangle.
	 *
	 * @param x Initial left edge.
	 * @param y Initial top edge.
	 * @param width Initial width.
	 * @param height Initial height.
	 */
	public function new(x:Float = 0.0, y:Float = 0.0, width:Float = 0.0, height:Float = 0.0)
	{
		this.x = x;
		this.y = y;
		this.width = width;
		this.height = height;
	}

	/**
	 * Sets all rectangle fields at once.
	 *
	 * @param x New left edge.
	 * @param y New top edge.
	 * @param width New width.
	 * @param height New height.
	 * @return This rectangle for chaining.
	 */
	public function setTo(x:Float, y:Float, width:Float, height:Float):Rectangle
	{
		this.x = x;
		this.y = y;
		this.width = width;
		this.height = height;
		return this;
	}

	/**
	 * Copies all fields from another rectangle.
	 *
	 * @param other The rectangle to copy from.
	 * @return This rectangle for chaining.
	 */
	public function copyFrom(other:Rectangle):Rectangle
	{
		return setTo(other.x, other.y, other.width, other.height);
	}

	/**
	 * Returns `true` when the point lies inside the rectangle bounds.
	 *
	 * @param px Point x coordinate.
	 * @param py Point y coordinate.
	 * @return Whether the point is contained.
	 */
	public function contains(px:Float, py:Float):Bool
	{
		return px >= x && py >= y && px <= right && py <= bottom;
	}

	/**
	 * Returns `true` when the point lies inside the rectangle bounds.
	 *
	 * @param point The point to test.
	 * @return Whether the point is contained.
	 */
	public function containsPoint(point:Point):Bool
	{
		return point != null && contains(point.x, point.y);
	}

	/**
	 * Returns `true` when another rectangle lies wholly inside this one (edges may touch).
	 *
	 * @param other The rectangle to test.
	 * @return Whether the rectangle is contained.
	 */
	public function containsRect(other:Rectangle):Bool
	{
		return other != null && other.x >= x && other.y >= y && other.right <= right && other.bottom <= bottom;
	}

	/**
	 * Returns `true` when this rectangle overlaps another rectangle.
	 *
	 * @param other The rectangle to test.
	 * @return Whether the rectangles overlap.
	 */
	public function intersects(other:Rectangle):Bool
	{
		return other != null && right > other.x && other.right > x && bottom > other.y && other.bottom > y;
	}

	/**
	 * Computes the intersection between two rectangles.
	 *
	 * @param other The rectangle to intersect with.
	 * @param out Optional output rectangle.
	 * @return The intersection rectangle in `out` or a new rectangle.
	 */
	public function intersection(other:Rectangle, ?out:Rectangle):Rectangle
	{
		if (out == null) out = new Rectangle();
		if (other == null) return out.setTo(0.0, 0.0, 0.0, 0.0);

		var left = x > other.x ? x : other.x;
		var top = y > other.y ? y : other.y;
		var rightEdge = right < other.right ? right : other.right;
		var bottomEdge = bottom < other.bottom ? bottom : other.bottom;

		if (rightEdge <= left || bottomEdge <= top)
		{
			return out.setTo(0.0, 0.0, 0.0, 0.0);
		}

		return out.setTo(left, top, rightEdge - left, bottomEdge - top);
	}

	/** Returns a copy of this rectangle. */
	public function clone():Rectangle
	{
		return new Rectangle(x, y, width, height);
	}

	/**
	 * Grows the rectangle equally on all sides.
	 *
	 * @param dx Horizontal inflation amount per side.
	 * @param dy Vertical inflation amount per side.
	 * @return This rectangle for chaining.
	 */
	public function inflate(dx:Float, dy:Float):Rectangle
	{
		x -= dx;
		y -= dy;
		width += dx * 2.0;
		height += dy * 2.0;
		return this;
	}

	/**
	 * Moves the rectangle by a delta.
	 *
	 * @param dx Horizontal offset.
	 * @param dy Vertical offset.
	 * @return This rectangle for chaining.
	 */
	public function offset(dx:Float, dy:Float):Rectangle
	{
		x += dx;
		y += dy;
		return this;
	}

	/**
	 * Computes the union of this rectangle and another.
	 *
	 * @param other The rectangle to merge with.
	 * @param out Optional output rectangle.
	 * @return The union rectangle in `out` or a new rectangle.
	 */
	public function union(other:Rectangle, ?out:Rectangle):Rectangle
	{
		if (out == null) out = new Rectangle();
		if (other == null) return out.copyFrom(this);

		var minX = x < other.x ? x : other.x;
		var minY = y < other.y ? y : other.y;
		var maxX = right > other.right ? right : other.right;
		var maxY = bottom > other.bottom ? bottom : other.bottom;
		return out.setTo(minX, minY, maxX - minX, maxY - minY);
	}

	/**
	 * Returns `true` when all fields match exactly.
	 *
	 * @param other The rectangle to compare.
	 * @return Whether the rectangles are equal.
	 */
	public function equals(other:Rectangle):Bool
	{
		return other != null && x == other.x && y == other.y && width == other.width && height == other.height;
	}

	private inline function get_left():Float
	{
		return x;
	}

	private inline function set_left(value:Float):Float
	{
		width += x - value;
		x = value;
		return value;
	}

	private inline function get_top():Float
	{
		return y;
	}

	private inline function set_top(value:Float):Float
	{
		height += y - value;
		y = value;
		return value;
	}

	private function get_right():Float
	{
		return x + width;
	}

	private function get_bottom():Float
	{
		return y + height;
	}
}
