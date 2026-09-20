package gx.ui;

import lime.ui.KeyCode;
import gx.display.DisplayObject;
import gx.events.Event;
import gx.events.KeyboardEvent;
import gx.events.Pointer;
import gx.events.PointerDeviceType;
import gx.events.PointerEvent;
import gx.events.PointerPhase;
import gx.math.Point;
import gx.utils.CursorStyle;

/**
 * Themeable numeric slider with horizontal or vertical orientation.
 *
 * @event Event.CHANGE Dispatched when the slider value changes.
 */
class Slider extends Control
{
	/** Whether `Event.CHANGE` is dispatched continuously while dragging. */
	public var liveDragging:Bool = true;
	/** Maximum slider value. */
	public var maximum(get, set):Float;
	/** Minimum slider value. */
	public var minimum(get, set):Float;
	/** Minimum measured length of the control. */
	public var minLength:Float = 160.0;
	/** Slider orientation. */
	public var orientation(get, set):Orientation;
	/** Increment used for keyboard nudging and optional snapping. `0` means continuous. */
	public var stepSize(get, set):Float;
	/** Thickness of the track on its cross axis. */
	public var thickness:Float = 6.0;
	/** Factory used to create the track skin. */
	public var trackSkinFactory(get, set):Void->DisplayObject;
	/** Size of the thumb along both axes. */
	public var thumbSize:Float = 20.0;
	/** Factory used when the thumb does not vary by control state. */
	public var thumbSkinFactory(get, set):Void->DisplayObject;
	/** Factory used to resolve the thumb skin per control state. */
	public var thumbSkinStateFactory(get, set):ControlState->DisplayObject;
	/** Current slider value. */
	public var value(get, set):Float;
	/** Factory used to create the filled-range skin. */
	public var fillSkinFactory(get, set):Void->DisplayObject;

	private var currentThumbSkin:DisplayObject;
	private var dragPointerId:Int = -1;
	private var dragThumbOffset:Float = 0.0;
	private var dragging:Bool = false;
	private var fill:DisplayObject;
	private var fillSkinFactoryValue:Void->DisplayObject;
	private var helperPoint:Point = new Point();
	private var maximumValue:Float = 1.0;
	private var minimumValue:Float = 0.0;
	private var orientationValue:Orientation;
	private var stepSizeValue:Float = 0.0;
	private var thumb:DisplayObject;
	private var thumbHoverValue:Bool = false;
	private var thumbPositionValue:Float = 0.0;
	private var thumbSkinCache:Map<String, DisplayObject> = new Map();
	private var thumbSkinFactoryValue:Void->DisplayObject;
	private var thumbSkinStateFactoryValue:ControlState->DisplayObject;
	private var track:DisplayObject;
	private var trackSkinFactoryValue:Void->DisplayObject;
	private var valueValue:Float = 0.0;

	/**
	 * Creates a new slider.
	 *
	 * @param orientation The initial slider direction.
	 * @param applyThemeNow Whether the current theme should be applied immediately.
	 */
	public function new(orientation:Orientation = Orientation.HORIZONTAL, applyThemeNow:Bool = true)
	{
		super();
		focusable = true;
		cursor = CursorStyle.POINTER;
		interactiveChildren = false;
		orientationValue = Orientation.isValid(orientation) ? orientation : Orientation.HORIZONTAL;
		addEventListener(Event.ADDED_TO_STAGE, onAddedToStageSlider);
		addEventListener(Event.REMOVED_FROM_STAGE, onRemovedFromStageSlider);
		addEventListener(KeyboardEvent.KEY_DOWN, onKeyDownSlider);
		addEventListener(PointerEvent.POINTER, onTouch);
		if (applyThemeNow) applyCurrentTheme();
		invalidate();
	}

	/** @inheritDoc */
	public override function dispose():Void
	{
		removeEventListener(Event.ADDED_TO_STAGE, onAddedToStageSlider);
		removeEventListener(Event.REMOVED_FROM_STAGE, onRemovedFromStageSlider);
		removeEventListener(KeyboardEvent.KEY_DOWN, onKeyDownSlider);
		detachStageTouchListener();
		removeEventListener(PointerEvent.POINTER, onTouch);
		disposeTrack();
		disposeFill();
		clearThumbSkinCache();
		super.dispose();
	}

	/** @inheritDoc */
	@:noCompletion
	@:dox(hide)
	public override function draw():Void
	{
		ensureSkins();

		var measuredLength = Math.max(minLength, thumbSize * 4.0);
		if (orientationValue == Orientation.VERTICAL) setMeasuredSize(Math.max(thickness, thumbSize), measuredLength);
		else setMeasuredSize(measuredLength, Math.max(thickness, thumbSize));

		var axisLength = orientationValue == Orientation.VERTICAL ? getActualHeight() : getActualWidth();
		var travel = Math.max(0.0, axisLength - thumbSize);
		var trackStart = thumbSize * 0.5;
		var normalized = getNormalizedValue();
		var fillLength = travel * normalized;
		thumbPositionValue = orientationValue == Orientation.VERTICAL ? travel * (1.0 - normalized) : travel * normalized;

		if (orientationValue == Orientation.VERTICAL)
		{
			var trackX = (getActualWidth() - thickness) * 0.5;
			applySkinSize(track, thickness, travel);
			if (track != null)
			{
				track.x = trackX;
				track.y = trackStart;
			}

			applySkinSize(fill, thickness, fillLength);
			if (fill != null)
			{
				fill.x = trackX;
				fill.y = trackStart + travel - fillLength;
				fill.visible = fillLength > 0.0;
			}

			applySkinSize(thumb, thumbSize, thumbSize);
			if (thumb != null)
			{
				thumb.x = (getActualWidth() - thumbSize) * 0.5;
				thumb.y = thumbPositionValue;
			}
		}
		else
		{
			var trackY = (getActualHeight() - thickness) * 0.5;
			applySkinSize(track, travel, thickness);
			if (track != null)
			{
				track.x = trackStart;
				track.y = trackY;
			}

			applySkinSize(fill, fillLength, thickness);
			if (fill != null)
			{
				fill.x = trackStart;
				fill.y = trackY;
				fill.visible = fillLength > 0.0;
			}

			applySkinSize(thumb, thumbSize, thumbSize);
			if (thumb != null)
			{
				thumb.x = thumbPositionValue;
				thumb.y = (getActualHeight() - thumbSize) * 0.5;
			}
		}
	}

	private function ensureSkins():Void
	{
		if (track == null && trackSkinFactoryValue != null)
		{
			track = trackSkinFactoryValue();
			if (track != null)
			{
				track.interactive = false;
				addChild(track);
			}
		}

		if (fill == null && fillSkinFactoryValue != null)
		{
			fill = fillSkinFactoryValue();
			if (fill != null)
			{
				fill.interactive = false;
				addChild(fill);
			}
		}

		var nextThumb = resolveThumbSkin(resolveThumbState());
		if (thumb != nextThumb)
		{
			if (thumb != null && thumb.parent == this) removeChild(thumb);
			thumb = nextThumb;
			if (thumb != null)
			{
				thumb.interactive = false;
				addChild(thumb);
			}
		}
	}

	private function resolveThumbSkin(state:ControlState):DisplayObject
	{
		if (thumbSkinStateFactoryValue == null)
		{
			if (currentThumbSkin == null && thumbSkinFactoryValue != null)
			{
				currentThumbSkin = thumbSkinFactoryValue();
			}
			return currentThumbSkin;
		}

		var key = Std.string(state);
		var cached = thumbSkinCache.get(key);
		if (cached != null) return cached;
		cached = thumbSkinStateFactoryValue(state);
		if (cached != null)
		{
			thumbSkinCache.set(key, cached);
		}
		return cached;
	}

	private function resolveThumbState():ControlState
	{
		if (!enabled) return ControlState.DISABLED;
		if (dragging) return ControlState.DOWN;
		if (thumbHoverValue) return ControlState.OVER;
		return ControlState.UP;
	}

	private function clearThumbSkinCache():Void
	{
		for (skin in thumbSkinCache)
		{
			if (skin.parent != null) skin.removeFromParent();
			skin.dispose();
		}
		thumbSkinCache = new Map();
		if (currentThumbSkin != null)
		{
			if (currentThumbSkin.parent != null) currentThumbSkin.removeFromParent();
			currentThumbSkin.dispose();
			currentThumbSkin = null;
		}
		thumb = null;
	}

	private static function applySkinSize(display:DisplayObject, width:Float, height:Float):Void
	{
		if (display == null) return;
		var resizable:IControlSkin = Std.isOfType(display, IControlSkin) ? cast display : null;
		if (resizable != null) resizable.setSize(width, height);
		else
		{
			display.width = width;
			display.height = height;
		}
	}

	private function onTouch(event:Event):Void
	{
		var pointerEvent:PointerEvent = cast event;
		var pointer = dragging ? pointerEvent.getPointer(this, null, dragPointerId) : pointerEvent.getPointer(this);
		if (pointer == null || !enabled)
		{
			if (!dragging && thumbHoverValue)
			{
				thumbHoverValue = false;
				invalidate();
			}
			return;
		}

		globalToLocal(pointer.globalX, pointer.globalY, helperPoint);
		var coord = orientationValue == Orientation.VERTICAL ? helperPoint.y : helperPoint.x;
		var isOverThumb = isLocalPointOverThumb(helperPoint.x, helperPoint.y);

		switch (pointer.phase)
		{
			case PointerPhase.HOVER:
				if (thumbHoverValue != isOverThumb)
				{
					thumbHoverValue = isOverThumb;
					invalidate();
				}

			case PointerPhase.BEGAN:
				if (pointer.deviceType == PointerDeviceType.MOUSE && pointer.button != 0) return;
				dragging = true;
				dragPointerId = pointer.id;
				dragThumbOffset = isOverThumb ? coord - getThumbCenterCoord() : 0.0;
				thumbHoverValue = isOverThumb;
				setValueFromCenterCoord(coord - dragThumbOffset, liveDragging);
				invalidate();

			case PointerPhase.MOVED:
				if (pointer.deviceType == PointerDeviceType.MOUSE && pointer.button != 0) return;
				if (dragging)
				{
					setValueFromCenterCoord(coord - dragThumbOffset, liveDragging);
				}
				else if (thumbHoverValue != isOverThumb)
				{
					thumbHoverValue = isOverThumb;
					invalidate();
				}

			case PointerPhase.ENDED:
				if (pointer.deviceType == PointerDeviceType.MOUSE && pointer.button != 0) return;
				finishDrag(isOverThumb);

			default:
		}
	}

	private function onKeyDownSlider(event:Event):Void
	{
		if (!enabled || !isFocused) return;
		var keyboardEvent:KeyboardEvent = cast event;
		var step = resolveKeyboardStep();
		var page = step * 5.0;
		switch (keyboardEvent.keyCode)
		{
			case KeyCode.HOME:
				setValueInternal(minimumValue, true);
			case KeyCode.END:
				setValueInternal(maximumValue, true);
			case KeyCode.PAGE_UP:
				setValueInternal(valueValue + page, true);
			case KeyCode.PAGE_DOWN:
				setValueInternal(valueValue - page, true);
			case KeyCode.UP:
				if (orientationValue == Orientation.VERTICAL) setValueInternal(valueValue + step, true);
			case KeyCode.DOWN:
				if (orientationValue == Orientation.VERTICAL) setValueInternal(valueValue - step, true);
			case KeyCode.LEFT:
				if (orientationValue == Orientation.HORIZONTAL) setValueInternal(valueValue - step, true);
			case KeyCode.RIGHT:
				if (orientationValue == Orientation.HORIZONTAL) setValueInternal(valueValue + step, true);
			default:
		}
	}

	private function onAddedToStageSlider(_):Void
	{
		attachStageTouchListener();
	}

	private function onRemovedFromStageSlider(_):Void
	{
		detachStageTouchListener();
		if (thumbHoverValue || dragging)
		{
			dragging = false;
			dragPointerId = -1;
			dragThumbOffset = 0.0;
			thumbHoverValue = false;
			invalidate();
		}
	}

	private function attachStageTouchListener():Void
	{
		if (stage != null) stage.addEventListener(PointerEvent.POINTER, onStageTouch);
	}

	private function detachStageTouchListener():Void
	{
		if (stage != null) stage.removeEventListener(PointerEvent.POINTER, onStageTouch);
	}

	private function onStageTouch(event:Event):Void
	{
		if (!enabled || stage == null) return;
		var pointerEvent:PointerEvent = cast event;

		if (dragging)
		{
			var dragPointer = pointerEvent.getPointer(stage, null, dragPointerId);
			if (dragPointer != null && !dragPointer.targets(this))
			{
				globalToLocal(dragPointer.globalX, dragPointer.globalY, helperPoint);
				var coord = orientationValue == Orientation.VERTICAL ? helperPoint.y : helperPoint.x;
				switch (dragPointer.phase)
				{
					case PointerPhase.MOVED, PointerPhase.HOVER:
						setValueFromCenterCoord(coord - dragThumbOffset, liveDragging);
						if (thumbHoverValue)
						{
							thumbHoverValue = false;
							invalidate();
						}

					case PointerPhase.ENDED:
						finishDrag(false);

					default:
				}
			}
			return;
		}

		var hoverPointer:Pointer = pointerEvent.getPointer(stage, PointerPhase.HOVER, -1, PointerDeviceType.MOUSE);
		if (hoverPointer == null)
		{
			if (thumbHoverValue)
			{
				thumbHoverValue = false;
				invalidate();
			}
			return;
		}

		globalToLocal(hoverPointer.globalX, hoverPointer.globalY, helperPoint);
		var isOverThumb = isLocalPointOverThumb(helperPoint.x, helperPoint.y);
		if (thumbHoverValue != isOverThumb)
		{
			thumbHoverValue = isOverThumb;
			invalidate();
		}
	}

	private inline function isLocalPointOverThumb(localX:Float, localY:Float):Bool
	{
		if (orientationValue == Orientation.VERTICAL)
		{
			var thumbX = (getActualWidth() - thumbSize) * 0.5;
			return localX >= thumbX && localX <= thumbX + thumbSize && localY >= thumbPositionValue && localY <= thumbPositionValue + thumbSize;
		}
		var thumbY = (getActualHeight() - thumbSize) * 0.5;
		return localY >= thumbY && localY <= thumbY + thumbSize && localX >= thumbPositionValue && localX <= thumbPositionValue + thumbSize;
	}

	private inline function getThumbCenterCoord():Float
	{
		return thumbPositionValue + thumbSize * 0.5;
	}

	private inline function getTrackTravel():Float
	{
		var axisLength = orientationValue == Orientation.VERTICAL ? getActualHeight() : getActualWidth();
		return Math.max(0.0, axisLength - thumbSize);
	}

	private inline function getTrackStart():Float
	{
		return thumbSize * 0.5;
	}

	private function getNormalizedValue():Float
	{
		var range = maximumValue - minimumValue;
		if (range <= 0.0) return 0.0;
		return (valueValue - minimumValue) / range;
	}

	private function valueFromCenterCoord(centerCoord:Float):Float
	{
		var travel = getTrackTravel();
		if (travel <= 0.0) return minimumValue;

		var normalized = (centerCoord - getTrackStart()) / travel;
		if (orientationValue == Orientation.VERTICAL) normalized = 1.0 - normalized;
		if (normalized < 0.0) normalized = 0.0;
		else if (normalized > 1.0) normalized = 1.0;
		return minimumValue + normalized * (maximumValue - minimumValue);
	}

	private function clampValue(value:Float):Float
	{
		if (value < minimumValue) return minimumValue;
		if (value > maximumValue) return maximumValue;
		return value;
	}

	private function snapValue(value:Float):Float
	{
		// The ends stay reachable when the range is not a whole number of steps: 0 to 10 by 3 reaches 10, not 9.
		if (value <= minimumValue) return minimumValue;
		if (value >= maximumValue) return maximumValue;
		if (stepSizeValue <= 0.0) return value;
		var snapped = minimumValue + Math.round((value - minimumValue) / stepSizeValue) * stepSizeValue;
		return clampValue(snapped);
	}

	private function resolveKeyboardStep():Float
	{
		if (stepSizeValue > 0.0) return stepSizeValue;
		var range = maximumValue - minimumValue;
		return range > 0.0 ? range / 20.0 : 1.0;
	}

	private function setValueFromCenterCoord(centerCoord:Float, dispatch:Bool):Void
	{
		setValueInternal(valueFromCenterCoord(centerCoord), dispatch);
	}

	private function setValueInternal(value:Float, dispatch:Bool):Void
	{
		var resolved = snapValue(value);
		if (valueValue == resolved)
		{
			invalidate();
			return;
		}

		valueValue = resolved;
		invalidate();
		if (dispatch) dispatchEventWith(Event.CHANGE);
	}

	private function finishDrag(hovered:Bool):Void
	{
		var wasDragging = dragging;
		dragging = false;
		dragPointerId = -1;
		dragThumbOffset = 0.0;
		thumbHoverValue = hovered;
		invalidate();
		if (wasDragging && !liveDragging) dispatchEventWith(Event.CHANGE);
	}

	private function disposeTrack():Void
	{
		if (track == null) return;
		track.removeFromParent();
		track.dispose();
		track = null;
	}

	private function disposeFill():Void
	{
		if (fill == null) return;
		fill.removeFromParent();
		fill.dispose();
		fill = null;
	}

	private function get_minimum():Float
	{
		return minimumValue;
	}

	private function set_minimum(value:Float):Float
	{
		minimumValue = value;
		if (maximumValue < minimumValue) maximumValue = minimumValue;
		// Dispatch CHANGE if the new range re-clamps the value (setValueInternal
		// no-ops when the value is unchanged, so a no-op range change stays silent).
		setValueInternal(valueValue, true);
		return minimumValue;
	}

	private function get_maximum():Float
	{
		return maximumValue;
	}

	private function set_maximum(value:Float):Float
	{
		maximumValue = value < minimumValue ? minimumValue : value;
		setValueInternal(valueValue, true);
		return maximumValue;
	}

	private function get_value():Float
	{
		return valueValue;
	}

	private function set_value(value:Float):Float
	{
		setValueInternal(value, true);
		return valueValue;
	}

	private function get_orientation():Orientation
	{
		return orientationValue;
	}

	private function set_orientation(value:Orientation):Orientation
	{
		var resolved = Orientation.isValid(value) ? value : Orientation.HORIZONTAL;
		if (orientationValue == resolved) return resolved;
		orientationValue = resolved;
		invalidate();
		return resolved;
	}

	private function get_stepSize():Float
	{
		return stepSizeValue;
	}

	private function set_stepSize(value:Float):Float
	{
		stepSizeValue = value > 0.0 ? value : 0.0;
		setValueInternal(valueValue, false);
		return stepSizeValue;
	}

	private function get_trackSkinFactory():Void->DisplayObject
	{
		return trackSkinFactoryValue;
	}

	private function set_trackSkinFactory(value:Void->DisplayObject):Void->DisplayObject
	{
		trackSkinFactoryValue = value;
		disposeTrack();
		invalidate();
		return value;
	}

	private function get_fillSkinFactory():Void->DisplayObject
	{
		return fillSkinFactoryValue;
	}

	private function set_fillSkinFactory(value:Void->DisplayObject):Void->DisplayObject
	{
		fillSkinFactoryValue = value;
		disposeFill();
		invalidate();
		return value;
	}

	private function get_thumbSkinFactory():Void->DisplayObject
	{
		return thumbSkinFactoryValue;
	}

	private function set_thumbSkinFactory(value:Void->DisplayObject):Void->DisplayObject
	{
		thumbSkinFactoryValue = value;
		clearThumbSkinCache();
		invalidate();
		return value;
	}

	private function get_thumbSkinStateFactory():ControlState->DisplayObject
	{
		return thumbSkinStateFactoryValue;
	}

	private function set_thumbSkinStateFactory(value:ControlState->DisplayObject):ControlState->DisplayObject
	{
		if (thumbSkinStateFactoryValue == value) return value;
		thumbSkinStateFactoryValue = value;
		clearThumbSkinCache();
		invalidate();
		return value;
	}

	private override function set_enabled(value:Bool):Bool
	{
		var result = super.set_enabled(value);
		dragging = false;
		dragPointerId = -1;
		dragThumbOffset = 0.0;
		thumbHoverValue = false;
		invalidate();
		return result;
	}
}
