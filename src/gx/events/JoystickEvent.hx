package gx.events;

/**
 * Joystick connection and input event.
 */
class JoystickEvent extends Event
{
	/** Joystick axis movement event type. */
	public static inline var AXIS_MOVE:EventType<JoystickEvent> = "joystickAxisMove";

	/** Joystick button down event type. */
	public static inline var BUTTON_DOWN:EventType<JoystickEvent> = "joystickButtonDown";

	/** Joystick button up event type. */
	public static inline var BUTTON_UP:EventType<JoystickEvent> = "joystickButtonUp";

	/** Joystick connection event type. */
	public static inline var CONNECT:EventType<JoystickEvent> = "joystickConnect";

	/** Joystick disconnect event type. */
	public static inline var DISCONNECT:EventType<JoystickEvent> = "joystickDisconnect";

	/** Joystick hat movement event type. */
	public static inline var HAT_MOVE:EventType<JoystickEvent> = "joystickHatMove";

	/** Axis index, or `-1` when not applicable. */
	public var axis(default, null):Int;

	/** Button index, or `-1` when not applicable. */
	public var button(default, null):Int;

	/** Stable joystick GUID when available. */
	public var guid(default, null):String;

	/** Hat index, or `-1` when not applicable. */
	public var hat(default, null):Int;

	/** Host joystick identifier. */
	public var joystickId(default, null):Int;

	/** Human-readable joystick name when available. */
	public var joystickName(default, null):String;

	/** Hat position value. */
	public var position(default, null):Int;

	/** Analog value for axis movement. */
	public var value(default, null):Float;

	/**
	 * Creates a joystick event.
	 *
	 * @param type Event type.
	 * @param joystickId Host joystick identifier.
	 * @param guid Stable joystick GUID when available.
	 * @param joystickName Human-readable joystick name when available.
	 * @param axis Axis index, or `-1` when not applicable.
	 * @param button Button index, or `-1` when not applicable.
	 * @param value Analog value for axis movement.
	 * @param hat Hat index, or `-1` when not applicable.
	 * @param position Hat position value.
	 */
	public function new(type:String, joystickId:Int, ?guid:String, ?joystickName:String, axis:Int = -1, button:Int = -1, value:Float = 0.0, hat:Int = -1,
			position:Int = 0)
	{
		super(type);
		this.joystickId = joystickId;
		this.guid = guid;
		this.joystickName = joystickName;
		this.axis = axis;
		this.button = button;
		this.value = value;
		this.hat = hat;
		this.position = position;
	}
}
