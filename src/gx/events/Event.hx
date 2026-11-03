package gx.events;

/**
 * Base event type used throughout Graphaxe: Emitter's `emitter.Event`, with a payload in `data` and Graphaxe's
 * event names.
 *
 * Its target, current target, bubbling, stopping and cancelling are Emitter's, so a listener written against
 * `emitter.Event` takes Graphaxe's events too.
 */
class Event extends emitter.Event
{
	/** Dispatched when an object is added to a parent. */
	public static inline var ADDED:EventType<Event> = "added";

	/** Dispatched when an object enters the stage tree. */
	public static inline var ADDED_TO_STAGE:EventType<Event> = "addedToStage";

	/** Dispatched when an object is removed from a parent. */
	public static inline var REMOVED:EventType<Event> = "removed";

	/** Dispatched when an object leaves the stage tree. */
	public static inline var REMOVED_FROM_STAGE:EventType<Event> = "removedFromStage";

	/** Dispatched once per frame before normal update work. */
	public static inline var ENTER_FRAME:EventType<Event> = "enterFrame";

	/** Dispatched when a display object is asked to render. */
	public static inline var RENDER:EventType<Event> = "render";

	/** Generic completion event type. */
	public static inline var COMPLETE:EventType<Event> = "complete";

	/** Completion event used by sound playback. */
	public static inline var SOUND_COMPLETE:EventType<Event> = "soundComplete";

	/** Generic value-change event type. */
	public static inline var CHANGE:EventType<Event> = "change";

	/** Generic scroll event type. */
	public static inline var SCROLL:EventType<Event> = "scroll";

	/** Requests that an object remove itself from the juggler. */
	public static inline var REMOVE_FROM_JUGGLER:EventType<Event> = "removeFromJuggler";

	/** Emitted after an object has been removed from the juggler. */
	public static inline var REMOVED_FROM_JUGGLER:EventType<Event> = "removedFromJuggler";

	/** Dispatched when a runtime root object has been created. */
	public static inline var ROOT_CREATED:EventType<Event> = "rootCreated";

	/** Runtime-only loss notification. GPU work is already suspended; listeners
	 * must abandon owned native handles without any GPU calls or window activation.
	 * Runs before backend abandonment and before replacement allocations.
	 */
	public static inline var CONTEXT_LOST:EventType<Event> = "contextLost";

	/** Runtime-only notification before live context invalidation or disposal.
	 * Release external GPU resources normally while their owning context is usable.
	 * Not sent for physical loss; use CONTEXT_LOST's CPU-only path there.
	 */
	public static inline var CONTEXT_INVALIDATING:EventType<Event> = "contextInvalidating";

	/** Generic triggered or activated control event. */
	public static inline var TRIGGERED:EventType<Event> = "triggered";

	/** Generic activate event type. */
	public static inline var ACTIVATE:EventType<Event> = "activate";

	/** Generic deactivate event type. */
	public static inline var DEACTIVATE:EventType<Event> = "deactivate";

	/** Generic close event type. */
	public static inline var CLOSE:EventType<Event> = "close";

	/** Generic focus-in event type. */
	public static inline var FOCUS_IN:EventType<Event> = "focusIn";

	/** Generic focus-out event type. */
	public static inline var FOCUS_OUT:EventType<Event> = "focusOut";

	/** Optional event payload. */
	public var data:Dynamic;

	/**
	 * Creates an event instance.
	 *
	 * @param type Event type name.
	 * @param bubbles Whether the event should bubble.
	 * @param data Optional event payload.
	 * @param cancelable Whether a listener may prevent the event's default action.
	 */
	public function new(type:String, bubbles:Bool = false, data:Dynamic = null, cancelable:Bool = false)
	{
		super(type, bubbles, cancelable);
		this.data = data;
	}

	/** A copy to keep, with the same payload. */
	public override function clone():emitter.Event
	{
		var event = new Event(type, bubbles, data, cancelable);
		if (defaultPrevented) event.preventDefault();
		event.target = target;
		event.currentTarget = currentTarget;
		return event;
	}

	@:allow(gx.events)
	@:allow(gx.display)
	private function reset(type:String, bubbles:Bool = false, data:Dynamic = null, cancelable:Bool = false):Event
	{
		reuse();
		this.type = type;
		this.bubbles = bubbles;
		this.data = data;
		this.cancelable = cancelable;
		return this;
	}

	@:allow(gx.events)
	@:allow(gx.display)
	private inline function setTarget(value:emitter.IEmitter):Void
	{
		target = value;
	}

	@:allow(gx.events)
	@:allow(gx.display)
	private inline function setCurrentTarget(value:emitter.IEmitter):Void
	{
		currentTarget = value;
	}

	@:allow(gx.events)
	private function setData(value:Dynamic):Void
	{
		data = value;
	}
}
