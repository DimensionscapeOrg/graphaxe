package gx.events;

/**
 * Gamepad connection and input event.
 */
class GamepadEvent extends Event
{
	/** Gamepad axis movement event type. */
	public static inline var AXIS_MOVE:EventType<GamepadEvent> = "gamepadAxisMove";

	/** Gamepad button down event type. */
	public static inline var BUTTON_DOWN:EventType<GamepadEvent> = "gamepadButtonDown";

	/** Gamepad button up event type. */
	public static inline var BUTTON_UP:EventType<GamepadEvent> = "gamepadButtonUp";

	/** Gamepad connection event type. */
	public static inline var CONNECT:EventType<GamepadEvent> = "gamepadConnect";

	/** Gamepad disconnect event type. */
	public static inline var DISCONNECT:EventType<GamepadEvent> = "gamepadDisconnect";

	/** Axis index, or `-1` when not applicable. */
	public var axis(default, null):Int;

	/** Button index, or `-1` when not applicable. */
	public var button(default, null):Int;

	/** Host gamepad identifier. */
	public var gamepadId(default, null):Int;

	/** Human-readable gamepad name when available. */
	public var gamepadName(default, null):String;

	/** Stable gamepad GUID when available. */
	public var guid(default, null):String;

	/** Analog value for axis or pressure-like events. */
	public var value(default, null):Float;

	/**
	 * Creates a gamepad event.
	 *
	 * @param type Event type.
	 * @param gamepadId Host gamepad identifier.
	 * @param guid Stable gamepad GUID when available.
	 * @param gamepadName Human-readable gamepad name when available.
	 * @param axis Axis index, or `-1` when not applicable.
	 * @param button Button index, or `-1` when not applicable.
	 * @param value Analog value for axis or pressure-like events.
	 */
	public function new(type:String, gamepadId:Int, ?guid:String, ?gamepadName:String, axis:Int = -1, button:Int = -1, value:Float = 0.0)
	{
		super(type);
		this.gamepadId = gamepadId;
		this.guid = guid;
		this.gamepadName = gamepadName;
		this.axis = axis;
		this.button = button;
		this.value = value;
	}
}
