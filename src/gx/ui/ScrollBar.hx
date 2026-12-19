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

/**
 * Scroll bar control for a {@link ScrollContainer} or other numeric range.
 *
 * @event Event.SCROLL Dispatched when the scroll value changes through user interaction or scrolling APIs.
 */
class ScrollBar extends Control
{
	/** Whether `Event.SCROLL` is dispatched continuously while dragging the thumb. */
	public var liveDragging:Bool = true;
	/** Maximum scrollable value. */
	public var maximum(get, set):Float;
	/** Minimum scrollable value. */
	public var minimum(get, set):Float;
	/** Minimum measured length of the control. */
	public var minLength:Float = 120.0;
	/** Minimum size of the thumb along the scroll axis. */
	public var minThumbSize:Float = 28.0;
	/** Scroll direction used for layout and keyboard handling. */
	public var orientation(get, set):Orientation;
	/** Visible page size represented by the thumb. */
	public var pageSize(get, set):Float;
	/** Optional scroll container kept in sync with this scroll bar. */
	public var scrollTarget(get, set):ScrollContainer;
	/** Increment used for keyboard and track-based step scrolling. */
	public var stepSize(get, set):Float;
	/** Thickness of the control on its cross axis. */
	public var thickness:Float = 14.0;
	/** Factory used when the thumb does not vary by control state. */
	public var thumbSkinFactory(get, set):Void->DisplayObject;
	/** Factory used to resolve a thumb skin per control state. */
	public var thumbSkinStateFactory(get, set):ControlState->DisplayObject;
	/** Factory used to create the scroll track skin. */
	public var trackSkinFactory(get, set):Void->DisplayObject;
	/** Current scroll value. */
	public var value(get, set):Float;

	private var currentThumbSkin:DisplayObject;
	private var dragging:Bool = false;
	private var dragPointerId:Int = -1;
	private var dragStartCoord:Float = 0.0;
	private var dragStartValue:Float = 0.0;
	private var helperPoint:Point = new Point();
	private var maximumValue:Float = 100.0;
	private var minimumValue:Float = 0.0;
	private var orientationValue:Orientation;
	private var pageSizeValue:Float = 10.0;
	private var scrollTargetValue:ScrollContainer;
	private var thumb:DisplayObject;
	private var thumbHoverValue:Bool = false;
	private var thumbPositionValue:Float = 0.0;
	private var thumbSkinCache:Map<String, DisplayObject> = new Map();
	private var thumbSizeValue:Float = 0.0;
	private var thumbSkinFactoryValue:Void->DisplayObject;
	private var thumbSkinStateFactoryValue:ControlState->DisplayObject;
	private var track:DisplayObject;
	private var trackSkinFactoryValue:Void->DisplayObject;
	private var stepSizeValue:Float = 10.0;
	private var valueValue:Float = 0.0;

	/**
	 * Creates a new scroll bar.
	 *
	 * @param orientation The initial scroll axis.
	 * @param applyThemeNow Whether the current theme should be applied immediately.
	 */
	public function new(orientation:Orientation = Orientation.VERTICAL, applyThemeNow:Bool = true)
	{
		super();
		focusable = true;
		orientationValue = orientation;
		interactiveChildren = false;
		addEventListener(Event.ADDED_TO_STAGE, onAddedToStageScrollBar);
		addEventListener(Event.REMOVED_FROM_STAGE, onRemovedFromStageScrollBar);
		addEventListener(KeyboardEvent.KEY_DOWN, onKeyDownScrollBar);
		addEventListener(PointerEvent.POINTER, onTouch);
		if (!applyThemeNow) __setAutomaticTheme(false);
		if (applyThemeNow) applyCurrentTheme();
		invalidate();
	}

	/** @inheritDoc */
	public override function dispose():Void
	{
		removeEventListener(Event.ADDED_TO_STAGE, onAddedToStageScrollBar);
		removeEventListener(Event.REMOVED_FROM_STAGE, onRemovedFromStageScrollBar);
		removeEventListener(KeyboardEvent.KEY_DOWN, onKeyDownScrollBar);
		detachStageTouchListener();
		removeEventListener(PointerEvent.POINTER, onTouch);
		scrollTarget = null;
		clearThumbSkinCache();
		if (track != null) track.dispose();
		super.dispose();
	}

	/** @inheritDoc */
	@:noCompletion
	@:dox(hide)
	public override function draw():Void
	{
		syncFromScrollTarget();
		ensureSkins();

		var length = Math.max(minLength, orientationValue == Orientation.VERTICAL ? thickness * 6.0 : thickness * 12.0);
		if (orientationValue == Orientation.VERTICAL) setMeasuredSize(thickness, length);
		else setMeasuredSize(length, thickness);

		applySkinSize(track, getActualWidth(), getActualHeight());

		var travel = orientationValue == Orientation.VERTICAL ? getActualHeight() : getActualWidth();
		var range = Math.max(0.0, maximumValue - minimumValue);
		var page = Math.max(pageSizeValue, 0.0);
		var thumbSize = page > 0.0 && range + page > 0.0 ? travel * (page / (range + page)) : travel * 0.2;
		thumbSizeValue = Math.max(minThumbSize, Math.min(travel, thumbSize));
		var thumbTravel = Math.max(0.0, travel - thumbSizeValue);
		var normalized = range > 0.0 ? (valueValue - minimumValue) / range : 0.0;
		thumbPositionValue = thumbTravel * normalized;
		if (thumb == null) return;

		if (orientationValue == Orientation.VERTICAL)
		{
			applySkinSize(thumb, getActualWidth(), thumbSizeValue);
			thumb.x = 0.0;
			thumb.y = thumbPositionValue;
		}
		else
		{
			applySkinSize(thumb, thumbSizeValue, getActualHeight());
			thumb.x = thumbPositionValue;
			thumb.y = 0.0;
		}
	}

	private function ensureSkins():Void
	{
		if (track == null && trackSkinFactoryValue != null)
		{
			track = trackSkinFactoryValue();
			track.interactive = false;
			addChild(track);
		}
		var nextThumb = resolveThumbSkin(resolveThumbState());
		if (thumb != nextThumb)
		{
			if (thumb != null && thumb.parent == this) removeChild(thumb);
			thumb = nextThumb;
			if (thumb != null && thumb.parent != this) addChild(thumb);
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

	private function syncFromScrollTarget():Void
	{
		if (scrollTargetValue == null) return;
		scrollTargetValue.validate();
		if (orientationValue == Orientation.VERTICAL)
		{
			minimumValue = 0.0;
			pageSizeValue = scrollTargetValue.viewPortHeight;
			maximumValue = Math.max(0.0, scrollTargetValue.contentHeight - scrollTargetValue.viewPortHeight);
			valueValue = clampValue(scrollTargetValue.verticalScrollPosition);
		}
		else
		{
			minimumValue = 0.0;
			pageSizeValue = scrollTargetValue.viewPortWidth;
			maximumValue = Math.max(0.0, scrollTargetValue.contentWidth - scrollTargetValue.viewPortWidth);
			valueValue = clampValue(scrollTargetValue.horizontalScrollPosition);
		}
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
		var thumbStart = thumbPositionValue;
		var thumbEnd = thumbPositionValue + thumbSizeValue;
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
				if (isOverThumb)
				{
					dragging = true;
					dragPointerId = pointer.id;
					dragStartCoord = coord;
					dragStartValue = valueValue;
					thumbHoverValue = true;
					invalidate();
				}
				else if (coord < thumbStart)
				{
					setValueInternal(valueValue - Math.max(stepSizeValue, pageSizeValue), true);
				}
				else
				{
					setValueInternal(valueValue + Math.max(stepSizeValue, pageSizeValue), true);
				}

			case PointerPhase.MOVED:
				if (pointer.deviceType == PointerDeviceType.MOUSE && pointer.button != 0) return;
				if (dragging)
				{
					updateDragFromCoord(coord, liveDragging);
				}
				else if (thumbHoverValue != isOverThumb)
				{
					thumbHoverValue = isOverThumb;
					invalidate();
				}

			case PointerPhase.ENDED:
				if (pointer.deviceType == PointerDeviceType.MOUSE && pointer.button != 0) return;
				finishDrag(isOverThumb);

			case PointerPhase.CANCELLED:
				finishDrag(false);

			default:
		}
	}

	private function onKeyDownScrollBar(event:Event):Void
	{
		if (!enabled || !isFocused) return;
		var keyboardEvent:KeyboardEvent = cast event;
		switch (keyboardEvent.keyCode)
		{
			case KeyCode.HOME:
				setValueInternal(minimumValue, true);
			case KeyCode.END:
				setValueInternal(maximumValue, true);
			case KeyCode.PAGE_UP:
				setValueInternal(valueValue - Math.max(stepSizeValue, pageSizeValue), true);
			case KeyCode.PAGE_DOWN:
				setValueInternal(valueValue + Math.max(stepSizeValue, pageSizeValue), true);
			case KeyCode.UP:
				if (orientationValue == Orientation.VERTICAL) setValueInternal(valueValue - stepSizeValue, true);
			case KeyCode.DOWN:
				if (orientationValue == Orientation.VERTICAL) setValueInternal(valueValue + stepSizeValue, true);
			case KeyCode.LEFT:
				if (orientationValue == Orientation.HORIZONTAL) setValueInternal(valueValue - stepSizeValue, true);
			case KeyCode.RIGHT:
				if (orientationValue == Orientation.HORIZONTAL) setValueInternal(valueValue + stepSizeValue, true);
			default:
		}
	}

	private function onAddedToStageScrollBar(_):Void
	{
		attachStageTouchListener();
	}

	private function onRemovedFromStageScrollBar(_):Void
	{
		detachStageTouchListener();
		if (thumbHoverValue || dragging)
		{
			dragging = false;
			dragPointerId = -1;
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
					case PointerPhase.MOVED, PointerPhase.HOVER, PointerPhase.STATIONARY:
						updateDragFromCoord(coord, liveDragging);
						if (thumbHoverValue)
						{
							thumbHoverValue = false;
							invalidate();
						}

					case PointerPhase.ENDED, PointerPhase.CANCELLED:
						finishDrag(false);

					default:
				}
			}
			return;
		}

		var hoverPointer:Pointer = pointerEvent.getPointer(stage, PointerPhase.HOVER, -1, PointerDeviceType.MOUSE);
		if (hoverPointer == null)
		{
			if (!dragging && thumbHoverValue)
			{
				thumbHoverValue = false;
				invalidate();
			}
			return;
		}

		globalToLocal(hoverPointer.globalX, hoverPointer.globalY, helperPoint);
		var isOverThumb = isLocalPointOverThumb(helperPoint.x, helperPoint.y);
		if (!dragging && thumbHoverValue != isOverThumb)
		{
			thumbHoverValue = isOverThumb;
			invalidate();
		}
	}

	private inline function isLocalPointOverThumb(localX:Float, localY:Float):Bool
	{
		if (orientationValue == Orientation.VERTICAL)
		{
			return localX >= 0.0 && localX <= getActualWidth() && localY >= thumbPositionValue && localY <= thumbPositionValue + thumbSizeValue;
		}
		return localY >= 0.0 && localY <= getActualHeight() && localX >= thumbPositionValue && localX <= thumbPositionValue + thumbSizeValue;
	}

	private function updateDragFromCoord(coord:Float, dispatch:Bool):Void
	{
		var travel = Math.max(1.0, (orientationValue == Orientation.VERTICAL ? getActualHeight() : getActualWidth()) - thumbSizeValue);
		var range = Math.max(0.0, maximumValue - minimumValue);
		var nextValue = range > 0.0 ? dragStartValue + ((coord - dragStartCoord) / travel) * range : minimumValue;
		setValueInternal(nextValue, dispatch);
	}

	private function finishDrag(hovered:Bool):Void
	{
		var wasDragging = dragging;
		dragging = false;
		dragPointerId = -1;
		thumbHoverValue = hovered;
		invalidate();
		if (wasDragging && !liveDragging) dispatchEventWith(Event.SCROLL);
	}

	private function clampValue(value:Float):Float
	{
		if (value < minimumValue) return minimumValue;
		if (value > maximumValue) return maximumValue;
		return value;
	}

	private function setValueInternal(value:Float, dispatch:Bool):Void
	{
		var clamped = clampValue(value);
		if (valueValue == clamped)
		{
			invalidate();
			return;
		}

		valueValue = clamped;
		if (scrollTargetValue != null)
		{
			if (orientationValue == Orientation.VERTICAL) scrollTargetValue.verticalScrollPosition = clamped;
			else scrollTargetValue.horizontalScrollPosition = clamped;
		}
		invalidate();
		if (dispatch) dispatchEventWith(Event.SCROLL);
	}

	private function onScrollTargetScroll(_):Void
	{
		invalidate();
	}

	private function get_minimum():Float
	{
		return minimumValue;
	}

	private function set_minimum(value:Float):Float
	{
		minimumValue = value;
		if (maximumValue < minimumValue) maximumValue = minimumValue;
		setValueInternal(valueValue, false);
		return value;
	}

	private function get_maximum():Float
	{
		return maximumValue;
	}

	private function set_maximum(value:Float):Float
	{
		maximumValue = value < minimumValue ? minimumValue : value;
		setValueInternal(valueValue, false);
		return value;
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

	private function get_pageSize():Float
	{
		return pageSizeValue;
	}

	private function set_pageSize(value:Float):Float
	{
		pageSizeValue = value;
		invalidate();
		return value;
	}

	private function get_stepSize():Float
	{
		return stepSizeValue;
	}

	private function set_stepSize(value:Float):Float
	{
		stepSizeValue = value;
		return value;
	}

	private function get_orientation():Orientation
	{
		return orientationValue;
	}

	private function set_orientation(value:Orientation):Orientation
	{
		if (!Orientation.isValid(value)) value = Orientation.VERTICAL;
		orientationValue = value;
		invalidate();
		return value;
	}

	private function get_scrollTarget():ScrollContainer
	{
		return scrollTargetValue;
	}

	private function set_scrollTarget(value:ScrollContainer):ScrollContainer
	{
		if (scrollTargetValue == value) return value;
		if (scrollTargetValue != null)
		{
			scrollTargetValue.removeEventListener(Event.SCROLL, onScrollTargetScroll);
			scrollTargetValue.removeEventListener(Event.CHANGE, onScrollTargetScroll);
		}
		scrollTargetValue = value;
		if (scrollTargetValue != null)
		{
			scrollTargetValue.addEventListener(Event.SCROLL, onScrollTargetScroll);
			scrollTargetValue.addEventListener(Event.CHANGE, onScrollTargetScroll);
		}
		invalidate();
		return value;
	}

	private function get_trackSkinFactory():Void->DisplayObject
	{
		return trackSkinFactoryValue;
	}

	private function set_trackSkinFactory(value:Void->DisplayObject):Void->DisplayObject
	{
		if (track != null)
		{
			track.removeFromParent();
			track.dispose();
			track = null;
		}
		trackSkinFactoryValue = value;
		invalidate();
		return value;
	}

	private function get_thumbSkinFactory():Void->DisplayObject
	{
		return thumbSkinFactoryValue;
	}

	private function set_thumbSkinFactory(value:Void->DisplayObject):Void->DisplayObject
	{
		clearThumbSkinCache();
		thumbSkinFactoryValue = value;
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
		clearThumbSkinCache();
		thumbSkinStateFactoryValue = value;
		invalidate();
		return value;
	}

	private override function set_enabled(value:Bool):Bool
	{
		var result = super.set_enabled(value);
		dragging = false;
		dragPointerId = -1;
		thumbHoverValue = false;
		invalidate();
		return result;
	}
}
