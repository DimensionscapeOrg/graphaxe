package gx.events;

/**
 * Base event type used throughout Graphaxe.
 */
class Event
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

	/** Event type name. */
	public var type(default, null):String;

	/** Whether the event should bubble up the display tree. */
	public var bubbles(default, null):Bool;

	/** Whether the event exposes a cancelable default action. */
	public var cancelable(default, null):Bool;

	/** Whether a cancelable default action has been prevented. */
	public var defaultPrevented(default, null):Bool;

	/** Optional event payload. */
	public var data:Dynamic;

	/** Original event target. */
	public var target:Dynamic;

	/** Current dispatcher handling the event. */
	public var currentTarget:Dynamic;

	private var _stopsPropagation:Bool = false;
	private var _stopsImmediatePropagation:Bool = false;

	/**
	 * Creates an event instance.
	 *
	 * @param type Event type name.
	 * @param bubbles Whether the event should bubble.
	 * @param data Optional event payload.
	 */
	public function new(type:String, bubbles:Bool = false, data:Dynamic = null, cancelable:Bool = false)
	{
		this.type = type;
		this.bubbles = bubbles;
		this.data = data;
		this.cancelable = cancelable;
		this.defaultPrevented = false;
	}

	/** Stops propagation after the current dispatcher finishes its current listener. */
	public function stopPropagation():Void
	{
		_stopsPropagation = true;
	}

	/** Stops propagation immediately and prevents any remaining listeners on the current dispatcher. */
	public function stopImmediatePropagation():Void
	{
		_stopsPropagation = true;
		_stopsImmediatePropagation = true;
	}

	/** Prevents the event's default action when the event is cancelable. */
	public function preventDefault():Void
	{
		if (cancelable)
		{
			defaultPrevented = true;
		}
	}

	/** @return Whether propagation has been stopped. */
	public function get_stopsPropagation():Bool
	{
		return _stopsPropagation;
	}

	/** @return Whether immediate propagation has been stopped. */
	public function get_stopsImmediatePropagation():Bool
	{
		return _stopsImmediatePropagation;
	}

	@:allow(gx.events)
	@:allow(gx.display)
	private function reset(type:String, bubbles:Bool = false, data:Dynamic = null, cancelable:Bool = false):Event
	{
		this.type = type;
		this.bubbles = bubbles;
		this.data = data;
		this.cancelable = cancelable;
		defaultPrevented = false;
		target = null;
		currentTarget = null;
		_stopsPropagation = false;
		_stopsImmediatePropagation = false;
		return this;
	}

	@:allow(gx.events)
	@:allow(gx.display)
	private function setTarget(value:Dynamic):Void
	{
		target = value;
	}

	@:allow(gx.events)
	@:allow(gx.display)
	private function setCurrentTarget(value:Dynamic):Void
	{
		currentTarget = value;
	}

	@:allow(gx.events)
	private function setData(value:Dynamic):Void
	{
		data = value;
	}
}
