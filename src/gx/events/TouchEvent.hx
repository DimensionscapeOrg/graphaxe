package gx.events;

import gx.display.DisplayObject;

/**
 * Compatibility touch event built from touch-device pointers.
 */
class TouchEvent extends Event
{
	/** Event type dispatched for touch compatibility events. */
	public static inline var TOUCH:EventType<TouchEvent> = "touch";
	private static var nextDispatchMark:Int = 1;

	/** Whether Alt was pressed when the event was produced. */
	public var altKey(default, null):Bool;
	/** Whether Command or Meta was pressed when the event was produced. */
	public var commandKey(default, null):Bool;
	/** Whether Control was pressed when the event was produced. */
	public var ctrlKey(default, null):Bool;
	/** Whether Shift was pressed when the event was produced. */
	public var shiftKey(default, null):Bool;
	/** Latest timestamp among the touches carried by this event. */
	public var timestamp(default, null):Float;
	/** Copy of the touch snapshots carried by this event. */
	public var touches(get, never):Array<Touch>;

	private var dispatchMark:Int;
	private var touchesValue:Array<Touch>;

	/**
	 * Creates a touch event.
	 *
	 * @param type Event type name.
	 * @param touches Touch snapshots to carry with the event.
	 * @param shiftKey Whether Shift was pressed.
	 * @param ctrlKey Whether Control was pressed.
	 * @param altKey Whether Alt was pressed.
	 * @param commandKey Whether Command or Meta was pressed.
	 * @param bubbles Whether the event should bubble.
	 */
	public function new(type:String = TOUCH, ?touches:Array<Touch>, shiftKey:Bool = false, ctrlKey:Bool = false, altKey:Bool = false, commandKey:Bool = false,
			bubbles:Bool = true)
	{
		super(type, bubbles);
		this.shiftKey = shiftKey;
		this.ctrlKey = ctrlKey;
		this.altKey = altKey;
		this.commandKey = commandKey;
		dispatchMark = allocateDispatchMark();
		touchesValue = [];
		resetTouches(touches);
	}

	/**
	 * Collects touches that currently interact with a target.
	 *
	 * @param target Target display object to test against. `null` matches all targets.
	 * @param phase Optional phase filter.
	 * @param out Optional array to append results into.
	 * @return Matching touch snapshots.
	 */
	public function getTouches(target:DisplayObject, ?phase:TouchPhase, ?out:Array<Touch>):Array<Touch>
	{
		if (out == null) out = [];
		for (touch in touchesValue)
		{
			var correctTarget = target == null || touch.targets(target);
			var correctPhase = phase == null || touch.phase == phase;
			if (correctTarget && correctPhase)
			{
				out.push(touch);
			}
		}

		return out;
	}

	/**
	 * Returns the first touch that matches the supplied filters.
	 *
	 * @param target Target display object to test against. `null` matches all targets.
	 * @param phase Optional phase filter.
	 * @param id Optional specific touch identifier.
	 * @return The first matching touch, or `null`.
	 */
	public function getTouch(target:DisplayObject, ?phase:TouchPhase, id:Int = -1):Touch
	{
		for (touch in touchesValue)
		{
			var correctTarget = target == null || touch.targets(target);
			var correctPhase = phase == null || touch.phase == phase;
			if (!correctTarget || !correctPhase) continue;
			if (id < 0 || touch.id == id) return touch;
		}

		return null;
	}

	/**
	 * Checks whether any active touch in the event currently interacts with a target.
	 *
	 * @param target Target display object to test against. `null` matches all targets.
	 * @return `true` when an active touch matches.
	 */
	public function interactsWith(target:DisplayObject):Bool
	{
		for (touch in touchesValue)
		{
			if (touch.phase != TouchPhase.ENDED && touch.phase != TouchPhase.CANCELLED && (target == null || touch.targets(target))) return true;
		}
		return false;
	}

	@:allow(gx.events.PointerProcessor)
	private function resetToPointers(type:String, ?pointers:Array<Pointer>, shiftKey:Bool = false, ctrlKey:Bool = false, altKey:Bool = false, commandKey:Bool = false,
			bubbles:Bool = true):TouchEvent
	{
		reset(type, bubbles);
		this.shiftKey = shiftKey;
		this.ctrlKey = ctrlKey;
		this.altKey = altKey;
		this.commandKey = commandKey;
		dispatchMark = allocateDispatchMark();
		resetTouchPointers(pointers);
		return this;
	}

	@:allow(gx.events.PointerProcessor)
	private function dispatch(chain:Array<EventDispatcher>):Void
	{
		if (chain == null || chain.length == 0) return;

		var previousTarget = target;
		setTarget(chain[0]);
		var chainLength = bubbles ? chain.length : 1;

		for (index in 0...chainLength)
		{
			var chainElement = chain[index];
			if (chainElement == null) continue;
			if (chainElement.inputDispatchMark == dispatchMark) continue;

			chainElement.inputDispatchMark = dispatchMark;
			chainElement.__invokeEvent(this);
			if (get_stopsPropagation()) break;
		}

		setTarget(previousTarget);
	}

	private static inline function allocateDispatchMark():Int
	{
		var mark = nextDispatchMark++;
		if (nextDispatchMark == 0) nextDispatchMark = 1;
		return mark;
	}

	private function resetTouches(touches:Array<Touch>):Void
	{
		touchesValue.resize(0);
		if (touches != null)
		{
			for (touch in touches)
			{
				if (touch != null) touchesValue.push(touch);
			}
		}
		updateTimestamp();
	}

	private function resetTouchPointers(pointers:Array<Pointer>):Void
	{
		var nextTouchIndex = 0;
		if (pointers != null)
		{
			for (pointer in pointers)
			{
				if (pointer == null || pointer.deviceType != PointerDeviceType.TOUCH) continue;

				var touch = nextTouchIndex < touchesValue.length ? touchesValue[nextTouchIndex] : new Touch();
				touch.copyFromPointer(pointer);
				if (nextTouchIndex >= touchesValue.length) touchesValue.push(touch);
				else touchesValue[nextTouchIndex] = touch;
				nextTouchIndex++;
			}
		}

		touchesValue.resize(nextTouchIndex);
		updateTimestamp();
	}

	private function updateTimestamp():Void
	{
		timestamp = -1.0;
		for (touch in touchesValue)
		{
			if (touch.timestamp > timestamp) timestamp = touch.timestamp;
		}
	}

	/** @return Defensive copy of the touch snapshots carried by this event. */
	private function get_touches():Array<Touch>
	{
		return touchesValue.copy();
	}
}
