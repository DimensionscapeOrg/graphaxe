package gx.display;

/**
 * Declarative path command used by {@link Shape.drawGraphicsData}.
 */
enum ShapePathCommand
{
	/**
	 * Moves the current path cursor.
	 *
	 * @param x Target x-coordinate.
	 * @param y Target y-coordinate.
	 */
	MoveTo(x:Float, y:Float);

	/**
	 * Adds a straight path segment.
	 *
	 * @param x Target x-coordinate.
	 * @param y Target y-coordinate.
	 */
	LineTo(x:Float, y:Float);

	/**
	 * Adds a quadratic curve segment.
	 *
	 * @param controlX Control-point x-coordinate.
	 * @param controlY Control-point y-coordinate.
	 * @param anchorX End-point x-coordinate.
	 * @param anchorY End-point y-coordinate.
	 */
	CurveTo(controlX:Float, controlY:Float, anchorX:Float, anchorY:Float);
}
