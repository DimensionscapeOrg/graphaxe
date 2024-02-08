package gx.events;

/**
 * Event dispatched when a host view or stage viewport is resized.
 */
class ResizeEvent extends Event
{
	/** Resize event type. */
	public static inline var RESIZE:EventType<ResizeEvent> = "resize";

	/** New logical height. */
	public var height(default, null):Float;

	/** New device pixel ratio. */
	public var pixelRatio(default, null):Float;

	/** New logical width. */
	public var width(default, null):Float;

	/**
	 * Creates a resize event.
	 *
	 * @param width New logical width.
	 * @param height New logical height.
	 * @param pixelRatio New device pixel ratio.
	 */
	public function new(width:Float, height:Float, pixelRatio:Float = 1.0)
	{
		super(RESIZE);
		this.width = width;
		this.height = height;
		this.pixelRatio = pixelRatio;
	}
}
