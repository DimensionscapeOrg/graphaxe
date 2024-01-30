package gx.events;

/**
 * Keyboard event carrying a key code and modifier state.
 */
class KeyboardEvent extends Event
{
	/** Key-down event type. */
	public static inline var KEY_DOWN:EventType<KeyboardEvent> = "keyDown";

	/** Key-up event type. */
	public static inline var KEY_UP:EventType<KeyboardEvent> = "keyUp";

	/** Whether Alt was pressed. */
	public var altKey(default, null):Bool;

	/** Whether Command or Meta was pressed. */
	public var commandKey(default, null):Bool;

	/** Whether Control was pressed. */
	public var ctrlKey(default, null):Bool;

	/** Host key code. */
	public var keyCode(default, null):Int;

	/** Whether Shift was pressed. */
	public var shiftKey(default, null):Bool;

	/**
	 * Creates a keyboard event.
	 *
	 * @param type Event type, usually {@link KEY_DOWN} or {@link KEY_UP}.
	 * @param keyCode Host key code.
	 * @param shiftKey Whether Shift was pressed.
	 * @param ctrlKey Whether Control was pressed.
	 * @param altKey Whether Alt was pressed.
	 * @param commandKey Whether Command or Meta was pressed.
	 */
	public function new(type:String, keyCode:Int, shiftKey:Bool = false, ctrlKey:Bool = false, altKey:Bool = false, commandKey:Bool = false)
	{
		super(type, false, null, true);
		this.keyCode = keyCode;
		this.shiftKey = shiftKey;
		this.ctrlKey = ctrlKey;
		this.altKey = altKey;
		this.commandKey = commandKey;
	}
}
