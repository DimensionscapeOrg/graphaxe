package gx.events;

import emitter.Emitter;

/**
 * Lightweight event dispatcher used throughout Graphaxe: an `emitter.Emitter` with Graphaxe's names.
 *
 * `addEventListener`, `removeEventListener`, `hasEventListener`, `removeEventListeners` and `dispatchEvent` are
 * Emitter's `events.on`, `events.off`, `events.has`, `events.clear` and `events.dispatch`; `events` also has typed
 * signals (`events.emit`) beside the events. A listener added again for the same type is ignored; listeners run in
 * the order they were added, the higher `priority` first.
 */
class EventDispatcher extends Emitter
{
	@:allow(gx.events.PointerEvent)
	@:allow(gx.events.TouchEvent)
	private var inputDispatchMark:Int = 0;

	/** Creates an empty event dispatcher. */
	public function new()
	{
		super();
	}

	/**
	 * Adds a listener for events of `type`. Adding one already listening for the type does nothing.
	 *
	 * @param type Event type.
	 * @param listener Function called with each event.
	 * @param priority A higher priority runs earlier; listeners of one priority run in the order added.
	 */
	public inline function addEventListener<T:emitter.Event>(type:EventType<T>, listener:T->Void, priority:Int = 0):Void
	{
		events.on(type, listener, priority);
	}

	/**
	 * Removes a listener for events of `type`; nothing happens if it is not there.
	 *
	 * @param type Event type.
	 * @param listener The function added, a method read again included.
	 */
	public inline function removeEventListener<T:emitter.Event>(type:EventType<T>, listener:T->Void):Void
	{
		events.off(type, listener);
	}

	/**
	 * @param type Event type.
	 * @return Whether anything listens for events of `type`, at this moment.
	 */
	public inline function hasEventListener(type:String):Bool
	{
		return events.has(type);
	}

	/**
	 * Removes every listener for events of `type`, or every listener when `type` is null.
	 *
	 * @param type Event type, or null for all.
	 */
	public inline function removeEventListeners(?type:String):Void
	{
		if (type == null) events.clear();
		else events.clear(type);
	}

	/**
	 * Dispatches an event (see `emitter.Events.dispatch`): sets its target when it has none, and when it bubbles,
	 * carries it up through `getEventParent()`.
	 *
	 * @param event Event to dispatch.
	 * @return Whether anything on the way listened for it.
	 */
	public inline function dispatchEvent(event:emitter.Event):Bool
	{
		return events.dispatch(event);
	}

	/**
	 * Dispatches a new {@link Event} made from a type and a payload. The types of other events (`MouseEvent.CLICK`) don't
	 * compile here: what listens for those reads more than an `Event` has, so make the event and use `dispatchEvent`.
	 *
	 * @param type Event type.
	 * @param data Optional event payload.
	 * @param bubbles Whether the event should bubble.
	 * @return Whether anything on the way listened for it.
	 */
	public inline function dispatch(type:EventType<Event>, data:Dynamic = null, bubbles:Bool = false):Bool
	{
		return events.dispatch(new Event(type, bubbles, data));
	}

	/**
	 * Dispatches a new {@link Event} made from a type and a payload.
	 *
	 * @param type Event type.
	 * @param bubbles Whether the event should bubble.
	 * @param data Optional event payload.
	 * @return Whether anything on the way listened for it.
	 */
	public inline function dispatchEventWith(type:String, bubbles:Bool = false, data:Dynamic = null):Bool
	{
		return events.dispatch(new Event(type, bubbles, data));
	}
}
