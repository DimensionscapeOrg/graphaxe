package gx.display._internal;

import gx.display.ButtonState;
import gx.display.DisplayObject;
import gx.errors.ArgumentError;
import gx.events.Event;
import gx.events.Pointer;
import gx.events.PointerDeviceType;
import gx.events.PointerEvent;
import gx.events.PointerPhase;
import gx.math.Matrix;
import gx.math.Point;
import gx.math.Rectangle;

@:dox(hide)
class ButtonBehavior
{
	private static var helperBounds:Rectangle = new Rectangle();
	private static var helperMatrix:Matrix = new Matrix();
	private static var helperPoint:Point = new Point();

	public var abortDistance(get, set):Float;
	public var enabled(get, set):Bool;
	public var minHitAreaSize(get, set):Float;
	public var onStateChange(get, set):ButtonState->Void;
	public var state(get, set):ButtonState;
	public var target(get, never):DisplayObject;

	private var abortDistanceValue:Float;
	private var enabledValue:Bool = true;
	private var minHitAreaSizeValue:Float;
	private var onStateChangeValue:ButtonState->Void;
	private var stateValue:ButtonState = ButtonState.UP;
	private var targetObject:DisplayObject;
	private var triggerBounds:Rectangle;

	public function new(target:DisplayObject, onStateChange:ButtonState->Void, minHitAreaSize:Float = 44.0, abortDistance:Float = 50.0)
	{
		if (target == null) throw new ArgumentError("ButtonBehavior target cannot be null.");
		if (onStateChange == null) throw new ArgumentError("ButtonBehavior onStateChange cannot be null.");

		targetObject = target;
		targetObject.addEventListener(PointerEvent.POINTER, onTouch);
		onStateChangeValue = onStateChange;
		minHitAreaSizeValue = minHitAreaSize;
		abortDistanceValue = abortDistance;
		triggerBounds = new Rectangle();
	}

	public function dispose():Void
	{
		if (targetObject != null)
		{
			targetObject.removeEventListener(PointerEvent.POINTER, onTouch);
		}
	}

	public function hitTest(stageX:Float, stageY:Float):DisplayObject
	{
		if (targetObject == null || !targetObject.visible || !targetObject.interactive) return null;
		targetObject.globalToLocal(stageX, stageY, helperPoint);
		return hitTestLocal(helperPoint.x, helperPoint.y);
	}

	public function hitTestLocal(localX:Float, localY:Float):DisplayObject
	{
		if (targetObject == null || !targetObject.visible || !targetObject.interactive) return null;

		targetObject.getLocalBounds(helperBounds);
		var inflateX = minHitAreaSizeValue > helperBounds.width ? (minHitAreaSizeValue - helperBounds.width) * 0.5 : 0.0;
		var inflateY = minHitAreaSizeValue > helperBounds.height ? (minHitAreaSizeValue - helperBounds.height) * 0.5 : 0.0;
		var left = helperBounds.x - inflateX;
		var top = helperBounds.y - inflateY;
		var right = helperBounds.right + inflateX;
		var bottom = helperBounds.bottom + inflateY;
		if (localX < left || localX > right || localY < top || localY > bottom) return null;
		return targetObject;
	}

	private function onTouch(event:Event):Void
	{
		var pointerEvent:PointerEvent = cast event;
		var pointer:Pointer = pointerEvent != null ? pointerEvent.getPointer(targetObject) : null;

		if (!enabledValue)
		{
			return;
		}
		else if (pointer == null)
		{
			state = ButtonState.UP;
		}
		else if (pointer.phase == PointerPhase.HOVER)
		{
			state = ButtonState.OVER;
		}
		else if (pointer.deviceType == PointerDeviceType.MOUSE && pointer.button != 0)
		{
			if (stateValue == ButtonState.DOWN) state = ButtonState.UP;
		}
		else if (pointer.phase == PointerPhase.BEGAN && stateValue != ButtonState.DOWN)
		{
			calculateTriggerBounds(triggerBounds);
			state = ButtonState.DOWN;
		}
		else if (pointer.phase == PointerPhase.MOVED)
		{
			var isWithinBounds = triggerBounds.contains(pointer.globalX, pointer.globalY);

			if (stateValue == ButtonState.DOWN && !isWithinBounds)
			{
				state = ButtonState.UP;
			}
			else if (stateValue == ButtonState.UP && isWithinBounds)
			{
				state = ButtonState.DOWN;
			}
		}
		else if (pointer.phase == PointerPhase.ENDED && stateValue == ButtonState.DOWN)
		{
			state = ButtonState.UP;
			if (!pointer.cancelled)
			{
				targetObject.dispatchBubble(Event.TRIGGERED);
			}
		}
	}

	private function calculateTriggerBounds(out:Rectangle):Rectangle
	{
		targetObject.getLocalBounds(helperBounds);
		targetObject.getWorldMatrix(helperMatrix);

		var left = helperBounds.x;
		var top = helperBounds.y;
		var right = helperBounds.right;
		var bottom = helperBounds.bottom;
		var topLeftX = helperMatrix.a * left + helperMatrix.c * top + helperMatrix.tx;
		var topLeftY = helperMatrix.b * left + helperMatrix.d * top + helperMatrix.ty;
		var topRightX = helperMatrix.a * right + helperMatrix.c * top + helperMatrix.tx;
		var topRightY = helperMatrix.b * right + helperMatrix.d * top + helperMatrix.ty;
		var bottomRightX = helperMatrix.a * right + helperMatrix.c * bottom + helperMatrix.tx;
		var bottomRightY = helperMatrix.b * right + helperMatrix.d * bottom + helperMatrix.ty;
		var bottomLeftX = helperMatrix.a * left + helperMatrix.c * bottom + helperMatrix.tx;
		var bottomLeftY = helperMatrix.b * left + helperMatrix.d * bottom + helperMatrix.ty;

		var minX = Math.min(Math.min(topLeftX, topRightX), Math.min(bottomRightX, bottomLeftX));
		var minY = Math.min(Math.min(topLeftY, topRightY), Math.min(bottomRightY, bottomLeftY));
		var maxX = Math.max(Math.max(topLeftX, topRightX), Math.max(bottomRightX, bottomLeftX));
		var maxY = Math.max(Math.max(topLeftY, topRightY), Math.max(bottomRightY, bottomLeftY));
		return out.setTo(minX - abortDistanceValue, minY - abortDistanceValue, (maxX - minX) + abortDistanceValue * 2.0, (maxY - minY) + abortDistanceValue * 2.0);
	}

	private function get_abortDistance():Float
	{
		return abortDistanceValue;
	}

	private function set_abortDistance(value:Float):Float
	{
		abortDistanceValue = value;
		return value;
	}

	private function get_enabled():Bool
	{
		return enabledValue;
	}

	private function set_enabled(value:Bool):Bool
	{
		if (enabledValue != value)
		{
			enabledValue = value;
			state = value ? ButtonState.UP : ButtonState.DISABLED;
		}
		return enabledValue;
	}

	private function get_minHitAreaSize():Float
	{
		return minHitAreaSizeValue;
	}

	private function set_minHitAreaSize(value:Float):Float
	{
		minHitAreaSizeValue = value;
		return value;
	}

	private function get_onStateChange():ButtonState->Void
	{
		return onStateChangeValue;
	}

	private function set_onStateChange(value:ButtonState->Void):ButtonState->Void
	{
		onStateChangeValue = value;
		return value;
	}

	private function get_state():ButtonState
	{
		return stateValue;
	}

	private function set_state(value:ButtonState):ButtonState
	{
		if (stateValue != value)
		{
			if (!ButtonState.isValid(value)) throw new ArgumentError("Invalid button state: " + value);
			stateValue = value;
			onStateChangeValue(value);
		}
		return value;
	}

	private function get_target():DisplayObject
	{
		return targetObject;
	}
}
