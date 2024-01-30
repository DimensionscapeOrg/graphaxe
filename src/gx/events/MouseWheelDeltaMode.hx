package gx.events;

/** Units used by a mouse wheel event. */
enum abstract MouseWheelDeltaMode(Int) from Int to Int
{
	/** Unknown or backend-specific wheel units. */
	public var UNKNOWN = 0;

	/** Pixel-based wheel units. */
	public var PIXEL = 1;

	/** Line-based wheel units. */
	public var LINE = 2;

	/** Page-based wheel units. */
	public var PAGE = 3;
}
