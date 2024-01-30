package gx.events;

import gx.display.DisplayObject;

/**
 * Mouse-specific event dispatched by the pointer processor and bubbled through the display tree.
 */
class MouseEvent extends Event
{
	/** Dispatched after a left-button press and release on the same target. */
	public static inline var CLICK:EventType<MouseEvent> = "click";
	/** Dispatched after a double left-click on the same target. */
	public static inline var DOUBLE_CLICK:EventType<MouseEvent> = "doubleClick";
	/** Dispatched after a middle-button press and release on the same target. */
	public static inline var MIDDLE_CLICK:EventType<MouseEvent> = "middleClick";
	/** Dispatched when the middle mouse button is pressed. */
	public static inline var MIDDLE_MOUSE_DOWN:EventType<MouseEvent> = "middleMouseDown";
	/** Dispatched when the middle mouse button is released. */
	public static inline var MIDDLE_MOUSE_UP:EventType<MouseEvent> = "middleMouseUp";
	/** Dispatched when the primary mouse button is pressed. */
	public static inline var MOUSE_DOWN:EventType<MouseEvent> = "mouseDown";
	/** Dispatched when the mouse moves over a target. */
	public static inline var MOUSE_MOVE:EventType<MouseEvent> = "mouseMove";
	/** Dispatched when the pointer leaves a target but remains within the display tree. */
	public static inline var MOUSE_OUT:EventType<MouseEvent> = "mouseOut";
	/** Dispatched when the pointer enters a target. */
	public static inline var MOUSE_OVER:EventType<MouseEvent> = "mouseOver";
	/** Dispatched when the primary mouse button is released. */
	public static inline var MOUSE_UP:EventType<MouseEvent> = "mouseUp";
	/** Dispatched for host mouse-wheel input. */
	public static inline var MOUSE_WHEEL:EventType<MouseEvent> = "mouseWheel";
	/** Dispatched when the pointer leaves a target or one of its descendants. */
	public static inline var ROLL_OUT:EventType<MouseEvent> = "rollOut";
	/** Dispatched when the pointer enters a target or one of its descendants. */
	public static inline var ROLL_OVER:EventType<MouseEvent> = "rollOver";
	/** Dispatched after a right-button press and release on the same target. */
	public static inline var RIGHT_CLICK:EventType<MouseEvent> = "rightClick";
	/** Dispatched when the right mouse button is pressed. */
	public static inline var RIGHT_MOUSE_DOWN:EventType<MouseEvent> = "rightMouseDown";
	/** Dispatched when the right mouse button is released. */
	public static inline var RIGHT_MOUSE_UP:EventType<MouseEvent> = "rightMouseUp";

	/** Whether Alt was pressed when the event was produced. */
	public var altKey(default, null):Bool;
	/** Mouse button index, typically `0` left, `1` middle, `2` right. */
	public var button(default, null):Int;
	/** Predicted or resolved click count for click-style mouse events. */
	public var clickCount(default, null):Int;
	/** Whether Command or Meta was pressed when the event was produced. */
	public var commandKey(default, null):Bool;
	/** Whether Control was pressed when the event was produced. */
	public var ctrlKey(default, null):Bool;
	/** Wheel delta unit reported by the host. */
	public var deltaMode(default, null):MouseWheelDeltaMode;
	/** Horizontal wheel delta, when available. */
	public var deltaX(default, null):Float;
	/** Vertical wheel delta, when available. */
	public var deltaY(default, null):Float;
	/** Pointer snapshot that produced the mouse event. */
	public var pointer(default, null):Pointer;
	/** Related rollover or rollout target when applicable. */
	public var relatedObject(default, null):DisplayObject;
	/** Whether Shift was pressed when the event was produced. */
	public var shiftKey(default, null):Bool;
	/** Event timestamp in seconds relative to the active pointer processor. */
	public var timestamp(default, null):Float;

	/**
	 * Creates a mouse event.
	 *
	 * @param type Event type name.
	 * @param pointer Pointer snapshot that produced the event.
	 * @param relatedObject Related rollover or rollout object, when relevant.
	 * @param shiftKey Whether Shift was pressed.
	 * @param ctrlKey Whether Control was pressed.
	 * @param altKey Whether Alt was pressed.
	 * @param commandKey Whether Command or Meta was pressed.
	 * @param bubbles Whether the event should bubble.
	 * @param deltaX Horizontal wheel delta.
	 * @param deltaY Vertical wheel delta.
	 * @param deltaMode Wheel delta unit reported by the host.
	 * @param clickCount Predicted or resolved click count.
	 */
	public function new(type:String, pointer:Pointer, ?relatedObject:DisplayObject, shiftKey:Bool = false, ctrlKey:Bool = false, altKey:Bool = false,
			commandKey:Bool = false, bubbles:Bool = true, deltaX:Float = 0.0, deltaY:Float = 0.0, deltaMode:MouseWheelDeltaMode = MouseWheelDeltaMode.UNKNOWN,
			clickCount:Int = 0)
	{
		super(type, bubbles);
		this.pointer = pointer;
		this.relatedObject = relatedObject;
		this.shiftKey = shiftKey;
		this.ctrlKey = ctrlKey;
		this.altKey = altKey;
		this.commandKey = commandKey;
		this.deltaX = deltaX;
		this.deltaY = deltaY;
		this.deltaMode = deltaMode;
		this.clickCount = clickCount;
		button = pointer != null ? pointer.button : -1;
		timestamp = pointer != null ? pointer.timestamp : -1.0;
	}

	@:allow(gx.events.PointerProcessor)
	private function dispatch(chain:Array<EventDispatcher>, chainLength:Int = -1):Void
	{
		if (chain == null || chain.length == 0) return;

		var previousTarget = target;
		var previousCurrentTarget = currentTarget;
		setTarget(chain[0]);

		var dispatchLength = chainLength >= 0 && chainLength < chain.length ? chainLength : chain.length;
		if (!bubbles && dispatchLength > 1) dispatchLength = 1;

		for (index in 0...dispatchLength)
		{
			var chainElement = chain[index];
			if (chainElement == null) continue;

			chainElement.__invokeEvent(this);
			if (get_stopsPropagation()) break;
		}

		setCurrentTarget(previousCurrentTarget);
		setTarget(previousTarget);
	}

	public var globalX(get, never):Float;
	public var globalY(get, never):Float;

	/** @return Pointer x-position in stage coordinates, or `NaN` when no pointer is attached. */
	private function get_globalX():Float
	{
		return pointer != null ? pointer.globalX : Math.NaN;
	}

	/** @return Pointer y-position in stage coordinates, or `NaN` when no pointer is attached. */
	private function get_globalY():Float
	{
		return pointer != null ? pointer.globalY : Math.NaN;
	}
}
