package gx.text.events;

import gx.events.Event;
import gx.events.EventType;

/**
 * Text-specific event dispatched by rich text features such as link activation.
 */
class TextEvent extends Event
{
	/** Dispatched when a hyperlink run is activated. */
	public static inline final LINK:EventType<TextEvent> = "link";

	/** Link payload or other text-specific event data. */
	public var text(default, null):String;

	/**
	 * Creates a text event.
	 *
	 * @param type Event type.
	 * @param text Event payload.
	 * @param bubbles Whether the event bubbles.
	 */
	public function new(type:String, text:String = "", bubbles:Bool = true)
	{
		super(type, bubbles);
		this.text = text;
	}
}
