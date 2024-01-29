package gx.events;

import gx.display.DisplayObject;

/**
 * Focus transition event carrying the related display object.
 */
class FocusEvent extends Event
{
	/** Focus-in event type. */
	public static inline var FOCUS_IN:EventType<FocusEvent> = cast Event.FOCUS_IN;

	/** Focus-out event type. */
	public static inline var FOCUS_OUT:EventType<FocusEvent> = cast Event.FOCUS_OUT;

	/** The other object involved in the focus transition, when known. */
	public var relatedObject(default, null):DisplayObject;

	/**
	 * Creates a focus event.
	 *
	 * @param type Event type, usually {@link Event.FOCUS_IN} or {@link Event.FOCUS_OUT}.
	 * @param relatedObject Other object involved in the focus transition.
	 */
	public function new(type:String, ?relatedObject:DisplayObject)
	{
		super(type);
		this.relatedObject = relatedObject;
	}
}
