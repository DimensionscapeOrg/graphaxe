package gx.events;

import gx.display.DisplayObject;

/**
 * Unified pointer event carrying one or more active pointer snapshots.
 */
class PointerEvent extends Event
{
	/** Event type dispatched for Graphaxe pointer input. */
	public static inline var POINTER:EventType<PointerEvent> = "pointer";
	private static var nextDispatchMark:Int = 1;

	/** Whether Alt was pressed when the event was produced. */
	public var altKey(default, null):Bool;
	/** Whether Command or Meta was pressed when the event was produced. */
	public var commandKey(default, null):Bool;
	/** Whether Control was pressed when the event was produced. */
	public var ctrlKey(default, null):Bool;
	/** Copy of the pointer snapshots carried by this event. */
	public var pointers(get, never):Array<Pointer>;
	/** Whether Shift was pressed when the event was produced. */
	public var shiftKey(default, null):Bool;
	/** Latest timestamp among the pointers carried by this event. */
	public var timestamp(default, null):Float;

	private var dispatchMark:Int;

	/**
	 * Creates a pointer event.
	 *
	 * @param type Event type name.
	 * @param pointers Pointer snapshots to carry with the event.
	 * @param shiftKey Whether Shift was pressed.
	 * @param ctrlKey Whether Control was pressed.
	 * @param altKey Whether Alt was pressed.
	 * @param commandKey Whether Command or Meta was pressed.
	 * @param bubbles Whether the event should bubble.
	 */
	public function new(type:String = POINTER, ?pointers:Array<Pointer>, shiftKey:Bool = false, ctrlKey:Bool = false, altKey:Bool = false, commandKey:Bool = false,
			bubbles:Bool = true)
	{
		super(type, bubbles, pointers != null ? pointers : []);
		this.shiftKey = shiftKey;
		this.ctrlKey = ctrlKey;
		this.altKey = altKey;
		this.commandKey = commandKey;
		dispatchMark = allocateDispatchMark();
		updateTimestamp(cast data);
	}

	/**
	 * Collects pointers that currently interact with a target.
	 *
	 * @param target Target display object to test against. `null` matches all targets.
	 * @param phase Optional phase filter.
	 * @param out Optional array to append results into.
	 * @param deviceType Optional device-type filter.
	 * @return Matching pointer snapshots.
	 */
	public function getPointers(target:DisplayObject, ?phase:PointerPhase, ?out:Array<Pointer>, ?deviceType:PointerDeviceType):Array<Pointer>
	{
		if (out == null) out = [];
		var currentPointers:Array<Pointer> = cast data;
		if (currentPointers == null) return out;

		for (pointer in currentPointers)
		{
			var correctTarget = target == null || pointer.targets(target);
			var correctPhase = phase == null || pointer.phase == phase;
			var correctDeviceType = deviceType == null || pointer.deviceType == deviceType;
			if (correctTarget && correctPhase && correctDeviceType)
			{
				out.push(pointer);
			}
		}

		return out;
	}

	/**
	 * Returns the first pointer that matches the supplied filters.
	 *
	 * @param target Target display object to test against. `null` matches all targets.
	 * @param phase Optional phase filter.
	 * @param id Optional specific pointer identifier.
	 * @param deviceType Optional device-type filter.
	 * @return The first matching pointer, or `null`.
	 */
	public function getPointer(target:DisplayObject, ?phase:PointerPhase, id:Int = -1, ?deviceType:PointerDeviceType):Pointer
	{
		var currentPointers:Array<Pointer> = cast data;
		if (currentPointers == null) return null;

		for (pointer in currentPointers)
		{
			var correctTarget = target == null || pointer.targets(target);
			var correctPhase = phase == null || pointer.phase == phase;
			var correctDeviceType = deviceType == null || pointer.deviceType == deviceType;
			if (!correctTarget || !correctPhase || !correctDeviceType) continue;
			if (id < 0 || pointer.id == id) return pointer;
		}

		return null;
	}

	/**
	 * Checks whether any non-ended pointer in the event currently interacts with a target.
	 *
	 * @param target Target display object to test against. `null` matches all targets.
	 * @return `true` when an active pointer matches.
	 */
	public function interactsWith(target:DisplayObject):Bool
	{
		var currentPointers:Array<Pointer> = cast data;
		if (currentPointers == null) return false;

		for (pointer in currentPointers)
		{
			if (pointer.phase != PointerPhase.ENDED && (target == null || pointer.targets(target))) return true;
		}
		return false;
	}

	@:allow(gx.events.PointerProcessor)
	@:allow(gx.events.TouchEvent)
	private function resetTo(type:String, ?pointers:Array<Pointer>, shiftKey:Bool = false, ctrlKey:Bool = false, altKey:Bool = false, commandKey:Bool = false,
			bubbles:Bool = true):PointerEvent
	{
		reset(type, bubbles, pointers != null ? pointers : []);
		this.shiftKey = shiftKey;
		this.ctrlKey = ctrlKey;
		this.altKey = altKey;
		this.commandKey = commandKey;
		dispatchMark = allocateDispatchMark();
		updateTimestamp(cast data);
		return this;
	}

	@:allow(gx.events.Pointer)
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

	private function updateTimestamp(currentPointers:Array<Pointer>):Void
	{
		timestamp = -1.0;
		if (currentPointers == null) return;

		for (pointer in currentPointers)
		{
			if (pointer.timestamp > timestamp) timestamp = pointer.timestamp;
		}
	}

	/** @return Defensive copy of the pointer snapshots carried by this event. */
	private function get_pointers():Array<Pointer>
	{
		var currentPointers:Array<Pointer> = cast data;
		return currentPointers != null ? currentPointers.copy() : [];
	}
}
