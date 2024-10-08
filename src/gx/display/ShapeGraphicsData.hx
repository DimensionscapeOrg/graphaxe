package gx.display;

/**
 * Declarative drawing command used by {@link Shape.drawGraphicsData}.
 */
enum ShapeGraphicsData
{
	/**
	 * Begins a solid fill.
	 *
	 * @param color Fill color in `0xRRGGBB` form.
	 * @param alpha Fill alpha in the range `0..1`.
	 */
	SolidFill(color:Int, alpha:Float);

	/**
	 * Replays a path command list into the current fill.
	 *
	 * @param commands Path commands to draw.
	 */
	Path(commands:Array<ShapePathCommand>);

	/** Ends the current fill. */
	EndFill;
}
