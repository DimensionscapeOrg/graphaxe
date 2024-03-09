package cases.events;

import gx.events.GamepadEvent;
import gx.events.JoystickEvent;
import gx.events.KeyboardEvent;
import gx.events.MouseWheelDeltaMode;
import gx.events.PointerDeviceType;
import gx.events.PointerPhase;
import gx.events.SensorEvent;
import gx.events.TouchPhase;
import utest.Assert;
import utest.Test;

class InputValueObjectTest extends Test
{
	public function testTypedInputEventsExposePayloadsAndEnumValues():Void
	{
		var gamepad = new GamepadEvent(GamepadEvent.BUTTON_DOWN, 5, "pad-guid", "Arcade Pad", 2, 7, 0.5);
		var joystick = new JoystickEvent(JoystickEvent.AXIS_MOVE, 3, "guid-1", "Pad", 1, 2, 0.75, 4, 8);
		var keyboard = new KeyboardEvent(KeyboardEvent.KEY_DOWN, 13, true, false, true, false);
		var sensor = new SensorEvent(9, "accelerometer", 1.5, -2.5, 0.25);

		Assert.equals(GamepadEvent.BUTTON_DOWN, gamepad.type);
		Assert.equals(5, gamepad.gamepadId);
		Assert.equals("pad-guid", gamepad.guid);
		Assert.equals("Arcade Pad", gamepad.gamepadName);
		Assert.equals(2, gamepad.axis);
		Assert.equals(7, gamepad.button);
		Assert.floatEquals(0.5, gamepad.value);

		Assert.equals(JoystickEvent.AXIS_MOVE, joystick.type);
		Assert.equals(3, joystick.joystickId);
		Assert.equals("guid-1", joystick.guid);
		Assert.equals("Pad", joystick.joystickName);
		Assert.equals(1, joystick.axis);
		Assert.equals(2, joystick.button);
		Assert.floatEquals(0.75, joystick.value);
		Assert.equals(4, joystick.hat);
		Assert.equals(8, joystick.position);

		Assert.equals(KeyboardEvent.KEY_DOWN, keyboard.type);
		Assert.equals(13, keyboard.keyCode);
		Assert.isTrue(keyboard.shiftKey);
		Assert.isFalse(keyboard.ctrlKey);
		Assert.isTrue(keyboard.altKey);
		Assert.isFalse(keyboard.commandKey);

		Assert.equals(SensorEvent.UPDATE, sensor.type);
		Assert.equals(9, sensor.sensorId);
		Assert.equals("accelerometer", sensor.sensorType);
		Assert.floatEquals(1.5, sensor.x);
		Assert.floatEquals(-2.5, sensor.y);
		Assert.floatEquals(0.25, sensor.z);

		Assert.equals(0, MouseWheelDeltaMode.UNKNOWN);
		Assert.equals(1, MouseWheelDeltaMode.PIXEL);
		Assert.equals(2, MouseWheelDeltaMode.LINE);
		Assert.equals(3, MouseWheelDeltaMode.PAGE);
		Assert.equals("hover", PointerPhase.HOVER);
		Assert.equals("began", PointerPhase.BEGAN);
		Assert.equals("moved", PointerPhase.MOVED);
		Assert.equals("stationary", PointerPhase.STATIONARY);
		Assert.equals("ended", PointerPhase.ENDED);
		Assert.equals("cancelled", PointerPhase.CANCELLED);
		Assert.equals("unknown", PointerDeviceType.UNKNOWN);
		Assert.equals("mouse", PointerDeviceType.MOUSE);
		Assert.equals("touch", PointerDeviceType.TOUCH);
		Assert.equals("pen", PointerDeviceType.PEN);
		Assert.equals("hover", TouchPhase.HOVER);
		Assert.equals("began", TouchPhase.BEGAN);
		Assert.equals("moved", TouchPhase.MOVED);
		Assert.equals("stationary", TouchPhase.STATIONARY);
		Assert.equals("ended", TouchPhase.ENDED);
		Assert.equals("cancelled", TouchPhase.CANCELLED);
		Assert.equals(TouchPhase.BEGAN, TouchPhase.fromPointer(PointerPhase.BEGAN));
		Assert.equals(TouchPhase.CANCELLED, TouchPhase.fromPointer(PointerPhase.ENDED, true));
		Assert.equals(PointerPhase.ENDED, TouchPhase.toPointerPhase(TouchPhase.CANCELLED));
		Assert.isTrue(TouchPhase.isValid(TouchPhase.MOVED));
		Assert.isFalse(TouchPhase.isValid(cast "dragging"));
	}
}
