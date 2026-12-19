package gx.ui;

import lime.ui.KeyCode;
import gx.display.DisplayObject;
import gx.display.DisplayObjectContainer;
import gx.display.Sprite;
import gx.events.Event;
import gx.events.KeyboardEvent;
import gx.events.MouseEvent;
import gx.events.MouseWheelDeltaMode;
import gx.events.PointerDeviceType;
import gx.events.PointerEvent;
import gx.events.PointerPhase;
import gx.math.Point;
import gx.math.Rectangle;

/**
 * Container that clips a viewport and exposes optional scroll bars.
 *
 * Children added directly to the container are routed into the scrollable content area
 * unless a custom `content` display object is assigned.
 *
 * @event Event.CHANGE Dispatched when measured content or viewport metrics change.
 * @event Event.SCROLL Dispatched when the horizontal or vertical scroll position changes.
 */
class ScrollContainer extends Control
{
	private static inline var KEYBOARD_SCROLL_STEP:Float = 32.0;

	/** Optional factory used to create a background skin behind the viewport. */
	public var backgroundSkinFactory(get, set):Void->DisplayObject;
	/** Optional external display object used as the scrollable content root. */
	public var content(get, set):DisplayObject;
	/** Measured or explicitly assigned content height. */
	public var contentHeight(get, never):Float;
	/** Measured or explicitly assigned content width. */
	public var contentWidth(get, never):Float;
	/** Enables drag-to-scroll behavior inside the viewport. */
	public var dragScrollEnabled:Bool = true;
	/** Optional horizontal scroll bar linked to this container. */
	public var horizontalScrollBar(get, set):ScrollBar;
	/** Current horizontal scroll position in content coordinates. */
	public var horizontalScrollPosition(get, set):Float;
	/** Whether a pointer drag scroll gesture is currently active. */
	public var isDraggingContent(get, never):Bool;
	/** Minimum height used by the default measurement logic. */
	public var minHeight:Float = 80.0;
	/** Minimum width used by the default measurement logic. */
	public var minWidth:Float = 120.0;
	/** Optional vertical scroll bar linked to this container. */
	public var verticalScrollBar(get, set):ScrollBar;
	/** Current vertical scroll position in content coordinates. */
	public var verticalScrollPosition(get, set):Float;
	/** Current visible viewport height after scroll bar layout. */
	public var viewPortHeight(get, never):Float;
	/** Current visible viewport width after scroll bar layout. */
	public var viewPortWidth(get, never):Float;

	private var backgroundSkin:DisplayObject;
	private var backgroundSkinFactoryValue:Void->DisplayObject;
	private var contentDisplayValue:DisplayObject;
	private var contentBoundsHelper:Rectangle = new Rectangle();
	/** The viewport's clip, reused: `clipRect` copies what it's given and ignores an unchanged one. */
	private var clipHelper:Rectangle = new Rectangle();
	private var contentHeightValue:Float = 0.0;
	private var contentSizeExplicit:Bool = false;
	private var contentView:Sprite;
	private var contentWidthValue:Float = 0.0;
	private var dragMovedValue:Bool = false;
	private var dragStartPoint:Point = new Point();
	private var dragStartScroll:Point = new Point();
	private var dragTouchID:Int = -1;
	private var helperPoint:Point = new Point();
	private var horizontalScrollBarValue:ScrollBar;
	private var horizontalScrollPositionValue:Float = 0.0;
	private var internalChildOpDepth:Int = 0;
	private var verticalScrollBarValue:ScrollBar;
	private var verticalScrollPositionValue:Float = 0.0;
	private var viewport:Sprite;
	private var viewportHeightValue:Float = 0.0;
	private var viewportWidthValue:Float = 0.0;
	private var lastChangeContentWidth:Float = -1.0;
	private var lastChangeContentHeight:Float = -1.0;
	private var lastChangeViewportWidth:Float = -1.0;
	private var lastChangeViewportHeight:Float = -1.0;

	/**
	 * Creates a new scroll container.
	 *
	 * @param applyThemeNow Set to `false` when subclasses want to finish configuration before
	 * theme skins are applied.
	 */
	public function new(applyThemeNow:Bool = true)
	{
		super();
		focusable = true;
		viewport = new Sprite();
		contentView = new Sprite();
		contentDisplayValue = contentView;
		addInternalChild(viewport);
		viewport.addChild(contentDisplayValue);
		addEventListener(KeyboardEvent.KEY_DOWN, onKeyDownScrollContainer);
		addEventListener(MouseEvent.MOUSE_WHEEL, onMouseWheelScrollContainer);
		addEventListener(PointerEvent.POINTER, onTouch);
		if (!applyThemeNow) __setAutomaticTheme(false);
		if (applyThemeNow) applyCurrentTheme();
		invalidate();
	}

	/** @inheritDoc */
	public override function dispose():Void
	{
		removeEventListener(KeyboardEvent.KEY_DOWN, onKeyDownScrollContainer);
		removeEventListener(MouseEvent.MOUSE_WHEEL, onMouseWheelScrollContainer);
		removeEventListener(PointerEvent.POINTER, onTouch);
		horizontalScrollBar = null;
		verticalScrollBar = null;
		if (backgroundSkin != null)
		{
			removeInternalChild(backgroundSkin);
			backgroundSkin.dispose();
			backgroundSkin = null;
		}
		super.dispose();
	}

	/**
	 * Overrides the measured content size used by layout and scroll range calculations.
	 *
	 * Call `clearContentSize()` to resume automatic measurement from the content display object.
	 *
	 * @param width Explicit content width in local coordinates.
	 * @param height Explicit content height in local coordinates.
	 */
	public function setContentSize(width:Float, height:Float):Void
	{
		var nextWidth = Math.max(0.0, width);
		var nextHeight = Math.max(0.0, height);
		if (contentSizeExplicit && contentWidthValue == nextWidth && contentHeightValue == nextHeight) return;
		contentWidthValue = nextWidth;
		contentHeightValue = nextHeight;
		contentSizeExplicit = true;
		invalidate();
	}

	/** Clears any explicit content size override and resumes automatic measurement. */
	public function clearContentSize():Void
	{
		if (!contentSizeExplicit) return;
		contentSizeExplicit = false;
		invalidate();
	}

	@:noCompletion
	@:dox(hide)
	public function measureWidth(contentWidth:Float):Float
	{
		return Math.max(minWidth, contentWidth);
	}

	@:noCompletion
	@:dox(hide)
	public function measureHeight(contentHeight:Float):Float
	{
		return Math.max(minHeight, contentHeight);
	}

	/** @inheritDoc */
	@:noCompletion
	@:dox(hide)
	public override function draw():Void
	{
		ensureBackgroundSkin();
		measureContentIfNeeded();
		setMeasuredSize(measureWidth(contentWidthValue), measureHeight(contentHeightValue));
		resolveViewportSize();
		clipHelper.setTo(0.0, 0.0, viewportWidthValue, viewportHeightValue);
		viewport.clipRect = clipHelper;
		applySkinSize(backgroundSkin, getActualWidth(), getActualHeight());
		clampScrollPositions();
		if (contentDisplayValue != null)
		{
			contentDisplayValue.x = -horizontalScrollPositionValue;
			contentDisplayValue.y = -verticalScrollPositionValue;
		}
		layoutScrollBars();
		dispatchMetricsChangeIfNeeded();
	}

	private function ensureBackgroundSkin():Void
	{
		if (backgroundSkin == null && backgroundSkinFactoryValue != null)
		{
			backgroundSkin = backgroundSkinFactoryValue();
			backgroundSkin.interactive = false;
			addInternalChildAt(backgroundSkin, 0);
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

	private function measureContentIfNeeded():Void
	{
		if (contentSizeExplicit) return;
		var target = contentDisplayValue != null ? contentDisplayValue : contentView;
		var bounds = target.getLocalBounds(contentBoundsHelper);
		contentWidthValue = Math.max(0.0, bounds.right);
		contentHeightValue = Math.max(0.0, bounds.bottom);
	}

	private function clampScrollPositions():Void
	{
		var maxX = Math.max(0.0, contentWidthValue - viewportWidthValue);
		var maxY = Math.max(0.0, contentHeightValue - viewportHeightValue);
		if (horizontalScrollPositionValue > maxX) horizontalScrollPositionValue = maxX;
		if (horizontalScrollPositionValue < 0.0) horizontalScrollPositionValue = 0.0;
		if (verticalScrollPositionValue > maxY) verticalScrollPositionValue = maxY;
		if (verticalScrollPositionValue < 0.0) verticalScrollPositionValue = 0.0;
	}

	private function resolveViewportSize():Void
	{
		var availableWidth = getActualWidth();
		var availableHeight = getActualHeight();
		var verticalThickness = verticalScrollBarValue != null ? verticalScrollBarValue.thickness : 0.0;
		var horizontalThickness = horizontalScrollBarValue != null ? horizontalScrollBarValue.thickness : 0.0;
		var needsVertical = false;
		var needsHorizontal = false;

		for (_ in 0...2)
		{
			var nextViewportWidth = Math.max(0.0, availableWidth - (needsVertical ? verticalThickness : 0.0));
			var nextViewportHeight = Math.max(0.0, availableHeight - (needsHorizontal ? horizontalThickness : 0.0));
			var nextNeedsVertical = verticalScrollBarValue != null && contentHeightValue > nextViewportHeight;
			var nextNeedsHorizontal = horizontalScrollBarValue != null && contentWidthValue > nextViewportWidth;
			if (nextNeedsVertical == needsVertical && nextNeedsHorizontal == needsHorizontal)
			{
				viewportWidthValue = nextViewportWidth;
				viewportHeightValue = nextViewportHeight;
				return;
			}
			needsVertical = nextNeedsVertical;
			needsHorizontal = nextNeedsHorizontal;
			viewportWidthValue = nextViewportWidth;
			viewportHeightValue = nextViewportHeight;
		}

		viewportWidthValue = Math.max(0.0, availableWidth - (needsVertical ? verticalThickness : 0.0));
		viewportHeightValue = Math.max(0.0, availableHeight - (needsHorizontal ? horizontalThickness : 0.0));
	}

	private function layoutScrollBars():Void
	{
		var maxX = Math.max(0.0, contentWidthValue - viewportWidthValue);
		var maxY = Math.max(0.0, contentHeightValue - viewportHeightValue);

		if (verticalScrollBarValue != null)
		{
			verticalScrollBarValue.x = viewportWidthValue;
			verticalScrollBarValue.y = 0.0;
			verticalScrollBarValue.height = viewportHeightValue;
			verticalScrollBarValue.minimum = 0.0;
			verticalScrollBarValue.maximum = maxY;
			verticalScrollBarValue.pageSize = viewportHeightValue;
			verticalScrollBarValue.value = verticalScrollPositionValue;
			verticalScrollBarValue.visible = maxY > 0.0;
		}

		if (horizontalScrollBarValue != null)
		{
			horizontalScrollBarValue.x = 0.0;
			horizontalScrollBarValue.y = viewportHeightValue;
			horizontalScrollBarValue.width = viewportWidthValue;
			horizontalScrollBarValue.minimum = 0.0;
			horizontalScrollBarValue.maximum = maxX;
			horizontalScrollBarValue.pageSize = viewportWidthValue;
			horizontalScrollBarValue.value = horizontalScrollPositionValue;
			horizontalScrollBarValue.visible = maxX > 0.0;
		}
	}

	private function dispatchMetricsChangeIfNeeded():Void
	{
		if (contentWidthValue == lastChangeContentWidth
			&& contentHeightValue == lastChangeContentHeight
			&& viewportWidthValue == lastChangeViewportWidth
			&& viewportHeightValue == lastChangeViewportHeight)
		{
			return;
		}

		lastChangeContentWidth = contentWidthValue;
		lastChangeContentHeight = contentHeightValue;
		lastChangeViewportWidth = viewportWidthValue;
		lastChangeViewportHeight = viewportHeightValue;
		dispatchEventWith(Event.CHANGE);
	}

	private function onTouch(event:Event):Void
	{
		if (!dragScrollEnabled || !enabled) return;
		var pointerEvent:PointerEvent = cast event;

		if (dragTouchID < 0)
		{
			var beganPointer = pointerEvent.getPointer(this, PointerPhase.BEGAN);
			if (beganPointer == null) return;
			if (beganPointer.deviceType == PointerDeviceType.MOUSE && beganPointer.button != 0) return;
			if (verticalScrollBarValue != null && verticalScrollBarValue.hitTest(beganPointer.globalX, beganPointer.globalY) != null) return;
			if (horizontalScrollBarValue != null && horizontalScrollBarValue.hitTest(beganPointer.globalX, beganPointer.globalY) != null) return;
			globalToLocal(beganPointer.globalX, beganPointer.globalY, helperPoint);
			if (helperPoint.x < 0.0 || helperPoint.y < 0.0 || helperPoint.x > viewportWidthValue || helperPoint.y > viewportHeightValue) return;
			if (contentWidthValue <= viewportWidthValue && contentHeightValue <= viewportHeightValue) return;

			dragTouchID = beganPointer.id;
			dragStartPoint.setTo(beganPointer.globalX, beganPointer.globalY);
			dragStartScroll.setTo(horizontalScrollPositionValue, verticalScrollPositionValue);
			dragMovedValue = false;
			return;
		}

		var pointer = pointerEvent.getPointer(this, null, dragTouchID);
		if (pointer == null) return;

		switch (pointer.phase)
		{
			case PointerPhase.MOVED:
				if (pointer.deviceType == PointerDeviceType.MOUSE && pointer.button != 0) return;
				var deltaX = pointer.globalX - dragStartPoint.x;
				var deltaY = pointer.globalY - dragStartPoint.y;
				if (Math.abs(deltaX) > 4.0 || Math.abs(deltaY) > 4.0) dragMovedValue = true;
				setScrollPositionsInternal(dragStartScroll.x - deltaX, dragStartScroll.y - deltaY, true);

			case PointerPhase.ENDED:
				if (pointer.deviceType == PointerDeviceType.MOUSE && pointer.button != 0) return;
				dragTouchID = -1;

			default:
		}
	}

	private function onKeyDownScrollContainer(event:Event):Void
	{
		if (Std.isOfType(this, List)) return;
		if (!enabled || !isFocused) return;
		validate();
		var keyboardEvent:KeyboardEvent = cast event;
		var canHorizontal = contentWidthValue > viewportWidthValue;
		var canVertical = contentHeightValue > viewportHeightValue;
		switch (keyboardEvent.keyCode)
		{
			case KeyCode.LEFT:
				if (canHorizontal) scrollByInternal(-KEYBOARD_SCROLL_STEP, 0.0, true);
			case KeyCode.RIGHT:
				if (canHorizontal) scrollByInternal(KEYBOARD_SCROLL_STEP, 0.0, true);
			case KeyCode.UP:
				if (canVertical) scrollByInternal(0.0, -KEYBOARD_SCROLL_STEP, true);
			case KeyCode.DOWN:
				if (canVertical) scrollByInternal(0.0, KEYBOARD_SCROLL_STEP, true);
			case KeyCode.PAGE_UP:
				if (canVertical) scrollByInternal(0.0, -viewportHeightValue, true);
				else if (canHorizontal) scrollByInternal(-viewportWidthValue, 0.0, true);
			case KeyCode.PAGE_DOWN:
				if (canVertical) scrollByInternal(0.0, viewportHeightValue, true);
				else if (canHorizontal) scrollByInternal(viewportWidthValue, 0.0, true);
			case KeyCode.HOME:
				if (canVertical) setScrollPositionsInternal(horizontalScrollPositionValue, 0.0, true);
				else if (canHorizontal) setScrollPositionsInternal(0.0, verticalScrollPositionValue, true);
			case KeyCode.END:
				if (canVertical) setScrollPositionsInternal(horizontalScrollPositionValue, contentHeightValue - viewportHeightValue, true);
				else if (canHorizontal) setScrollPositionsInternal(contentWidthValue - viewportWidthValue, verticalScrollPositionValue, true);
			default:
		}
	}

	private function onMouseWheelScrollContainer(event:Event):Void
	{
		if (!enabled) return;
		validate();
		var wheelEvent:MouseEvent = cast event;
		var unitX = resolveWheelUnit(wheelEvent.deltaMode, viewportWidthValue);
		var unitY = resolveWheelUnit(wheelEvent.deltaMode, viewportHeightValue);
		var deltaX = wheelEvent.deltaX * unitX;
		var deltaY = wheelEvent.deltaY * unitY;
		var canHorizontal = contentWidthValue > viewportWidthValue;
		var canVertical = contentHeightValue > viewportHeightValue;
		if (!canVertical && canHorizontal && deltaX == 0.0 && deltaY != 0.0) deltaX = deltaY;
		if (!canHorizontal && canVertical && deltaY == 0.0 && deltaX != 0.0) deltaY = deltaX;
		scrollByInternal(-deltaX, -deltaY, true);
	}

	private inline function scrollByInternal(deltaX:Float, deltaY:Float, dispatch:Bool):Bool
	{
		return setScrollPositionsInternal(horizontalScrollPositionValue + deltaX, verticalScrollPositionValue + deltaY, dispatch);
	}

	private function setScrollPositionsInternal(horizontal:Float, vertical:Float, dispatch:Bool):Bool
	{
		var maxX = Math.max(0.0, contentWidthValue - viewportWidthValue);
		var maxY = Math.max(0.0, contentHeightValue - viewportHeightValue);
		var nextX = horizontal < 0.0 ? 0.0 : (horizontal > maxX ? maxX : horizontal);
		var nextY = vertical < 0.0 ? 0.0 : (vertical > maxY ? maxY : vertical);
		if (horizontalScrollPositionValue == nextX && verticalScrollPositionValue == nextY)
		{
			invalidate();
			return false;
		}

		horizontalScrollPositionValue = nextX;
		verticalScrollPositionValue = nextY;
		invalidate();
		if (dispatch) dispatchEventWith(Event.SCROLL);
		return true;
	}

	private static function resolveWheelUnit(mode:MouseWheelDeltaMode, viewportSize:Float):Float
	{
		return switch (mode)
		{
			case MouseWheelDeltaMode.PIXEL: 1.0;
			case MouseWheelDeltaMode.PAGE: viewportSize > 0.0 ? viewportSize : 1.0;
			case MouseWheelDeltaMode.LINE, MouseWheelDeltaMode.UNKNOWN: KEYBOARD_SCROLL_STEP;
		};
	}

	private function addInternalChild(child:DisplayObject):DisplayObject
	{
		internalChildOpDepth++;
		var result = super.addChild(child);
		internalChildOpDepth--;
		return result;
	}

	private function addInternalChildAt(child:DisplayObject, index:Int):DisplayObject
	{
		internalChildOpDepth++;
		var result = super.addChildAt(child, index);
		internalChildOpDepth--;
		return result;
	}

	/** Removes one of the container's own parts (a scroll bar or the background skin): `removeChild` here means the
		content's, so `removeFromParent` would look for it there and leave it on screen. */
	private function removeInternalChild(child:DisplayObject):Void
	{
		if (child == null || child.parent != this) return;
		internalChildOpDepth++;
		super.removeChild(child);
		internalChildOpDepth--;
	}

	private function onVerticalScroll(_):Void
	{
		// The bar tells of it as well when it is put where the content already is
		if (verticalScrollBarValue == null || verticalScrollBarValue.value == verticalScrollPositionValue) return;
		verticalScrollPosition = verticalScrollBarValue.value;
	}

	private function onHorizontalScroll(_):Void
	{
		if (horizontalScrollBarValue == null || horizontalScrollBarValue.value == horizontalScrollPositionValue) return;
		horizontalScrollPosition = horizontalScrollBarValue.value;
	}

	/** @inheritDoc */
	public override function addChild(child:DisplayObject):DisplayObject
	{
		if (internalChildOpDepth > 0) return super.addChild(child);
		ensureContentViewActive();
		var result = contentView.addChild(child);
		invalidate();
		return result;
	}

	/** @inheritDoc */
	public override function addChildAt(child:DisplayObject, index:Int):DisplayObject
	{
		if (internalChildOpDepth > 0) return super.addChildAt(child, index);
		ensureContentViewActive();
		var result = contentView.addChildAt(child, index);
		invalidate();
		return result;
	}

	/** @inheritDoc */
	public override function removeChild(child:DisplayObject, dispose:Bool = false):DisplayObject
	{
		if (internalChildOpDepth > 0) return super.removeChild(child, dispose);
		if (contentDisplayValue != contentView && child == contentDisplayValue)
		{
			set_content(contentView);
			if (dispose) child.dispose();
			invalidate();
			return child;
		}
		var result = contentView.removeChild(child, dispose);
		invalidate();
		return result;
	}

	/** @inheritDoc */
	public override function removeChildAt(index:Int, dispose:Bool = false):DisplayObject
	{
		if (internalChildOpDepth > 0) return super.removeChildAt(index, dispose);
		if (contentDisplayValue != contentView)
		{
			if (index != 0) return null;
			var current = contentDisplayValue;
			set_content(contentView);
			if (dispose && current != null) current.dispose();
			invalidate();
			return current;
		}
		var result = contentView.removeChildAt(index, dispose);
		invalidate();
		return result;
	}

	/** @inheritDoc */
	public override function removeChildren(beginIndex:Int = 0, endIndex:Int = -1, dispose:Bool = false):Void
	{
		if (internalChildOpDepth > 0)
		{
			super.removeChildren(beginIndex, endIndex, dispose);
			return;
		}
		if (contentDisplayValue != contentView)
		{
			var current = contentDisplayValue;
			set_content(contentView);
			if (dispose && current != null) current.dispose();
			invalidate();
			return;
		}
		contentView.removeChildren(beginIndex, endIndex, dispose);
		invalidate();
	}

	/** @inheritDoc */
	public override function getChildAt(index:Int):DisplayObject
	{
		if (contentDisplayValue != contentView)
		{
			return index == 0 ? contentDisplayValue : null;
		}
		return contentView.getChildAt(index);
	}

	/** @inheritDoc */
	public override function getChildByName(name:String):DisplayObject
	{
		if (contentDisplayValue != contentView)
		{
			return contentDisplayValue != null && contentDisplayValue.name == name ? contentDisplayValue : null;
		}
		return contentView.getChildByName(name);
	}

	/** @inheritDoc */
	public override function getChildIndex(child:DisplayObject):Int
	{
		if (contentDisplayValue != contentView)
		{
			return child == contentDisplayValue ? 0 : -1;
		}
		return contentView.getChildIndex(child);
	}

	/** @inheritDoc */
	public override function getChildren():Array<DisplayObject>
	{
		if (contentDisplayValue != contentView)
		{
			return contentDisplayValue != null ? [contentDisplayValue] : [];
		}
		return contentView.getChildren();
	}

	/** @inheritDoc */
	public override function setChildIndex(child:DisplayObject, index:Int):Void
	{
		if (contentDisplayValue != contentView) return;
		contentView.setChildIndex(child, index);
		invalidate();
	}

	/** @inheritDoc */
	public override function swapChildren(child1:DisplayObject, child2:DisplayObject):Void
	{
		if (contentDisplayValue != contentView) return;
		contentView.swapChildren(child1, child2);
		invalidate();
	}

	/** @inheritDoc */
	public override function swapChildrenAt(index1:Int, index2:Int):Void
	{
		if (contentDisplayValue != contentView) return;
		contentView.swapChildrenAt(index1, index2);
		invalidate();
	}

	/** @inheritDoc */
	public override function sortChildren(compareFunction:DisplayObject->DisplayObject->Int):Void
	{
		if (contentDisplayValue != contentView) return;
		contentView.sortChildren(compareFunction);
		invalidate();
	}

	/** @inheritDoc */
	public override function contains(child:DisplayObject):Bool
	{
		if (child == this) return true;
		if (contentDisplayValue != contentView) return child == contentDisplayValue;
		return contentView.contains(child);
	}

	private function get_backgroundSkinFactory():Void->DisplayObject
	{
		return backgroundSkinFactoryValue;
	}

	private function set_backgroundSkinFactory(value:Void->DisplayObject):Void->DisplayObject
	{
		backgroundSkinFactoryValue = value;
		if (backgroundSkin != null)
		{
			removeInternalChild(backgroundSkin);
			backgroundSkin.dispose();
			backgroundSkin = null;
		}
		invalidate();
		return value;
	}

	private function get_content():DisplayObject
	{
		return contentDisplayValue;
	}

	private function set_content(value:DisplayObject):DisplayObject
	{
		var next = value != null ? value : contentView;
		if (contentDisplayValue == next) return next;
		if (contentDisplayValue != null && contentDisplayValue.parent == viewport)
		{
			viewport.removeChild(contentDisplayValue);
		}
		contentDisplayValue = next;
		if (contentDisplayValue.parent != viewport)
		{
			viewport.addChild(contentDisplayValue);
		}
		invalidate();
		return next;
	}

	private function get_horizontalScrollBar():ScrollBar
	{
		return horizontalScrollBarValue;
	}

	private function set_horizontalScrollBar(value:ScrollBar):ScrollBar
	{
		if (horizontalScrollBarValue == value) return value;
		if (horizontalScrollBarValue != null)
		{
			horizontalScrollBarValue.removeEventListener(Event.SCROLL, onHorizontalScroll);
			removeInternalChild(horizontalScrollBarValue);
		}
		horizontalScrollBarValue = value;
		if (horizontalScrollBarValue != null)
		{
			horizontalScrollBarValue.orientation = Orientation.HORIZONTAL;
			horizontalScrollBarValue.addEventListener(Event.SCROLL, onHorizontalScroll);
			addInternalChild(horizontalScrollBarValue);
		}
		invalidate();
		return value;
	}

	private function get_verticalScrollBar():ScrollBar
	{
		return verticalScrollBarValue;
	}

	private function set_verticalScrollBar(value:ScrollBar):ScrollBar
	{
		if (verticalScrollBarValue == value) return value;
		if (verticalScrollBarValue != null)
		{
			verticalScrollBarValue.removeEventListener(Event.SCROLL, onVerticalScroll);
			removeInternalChild(verticalScrollBarValue);
		}
		verticalScrollBarValue = value;
		if (verticalScrollBarValue != null)
		{
			verticalScrollBarValue.orientation = Orientation.VERTICAL;
			verticalScrollBarValue.addEventListener(Event.SCROLL, onVerticalScroll);
			addInternalChild(verticalScrollBarValue);
		}
		invalidate();
		return value;
	}

	private function get_horizontalScrollPosition():Float
	{
		return horizontalScrollPositionValue;
	}

	private function set_horizontalScrollPosition(value:Float):Float
	{
		horizontalScrollPositionValue = value;
		clampScrollPositions();
		invalidate();
		dispatchEventWith(Event.SCROLL);
		return horizontalScrollPositionValue;
	}

	private function get_verticalScrollPosition():Float
	{
		return verticalScrollPositionValue;
	}

	private function set_verticalScrollPosition(value:Float):Float
	{
		verticalScrollPositionValue = value;
		clampScrollPositions();
		invalidate();
		dispatchEventWith(Event.SCROLL);
		return verticalScrollPositionValue;
	}

	private override function get_numChildren():Int
	{
		if (contentDisplayValue != contentView)
		{
			return contentDisplayValue != null ? 1 : 0;
		}
		return contentView != null ? contentView.numChildren : 0;
	}

	private function get_viewPortWidth():Float
	{
		validate();
		return viewportWidthValue;
	}

	private function get_viewPortHeight():Float
	{
		validate();
		return viewportHeightValue;
	}

	private function get_contentWidth():Float
	{
		validate();
		return contentWidthValue;
	}

	private function get_contentHeight():Float
	{
		validate();
		return contentHeightValue;
	}

	private function get_isDraggingContent():Bool
	{
		return dragMovedValue;
	}

	private override function set_enabled(value:Bool):Bool
	{
		var result = super.set_enabled(value);
		if (!result)
		{
			dragTouchID = -1;
			dragMovedValue = false;
		}
		if (horizontalScrollBarValue != null) horizontalScrollBarValue.enabled = result;
		if (verticalScrollBarValue != null) verticalScrollBarValue.enabled = result;
		invalidate();
		return result;
	}

	@:allow(gx.ui)
	private inline function __getContentViewUnsafe():Sprite
	{
		return contentView;
	}

	private inline function ensureContentViewActive():Void
	{
		if (contentDisplayValue != contentView) set_content(contentView);
	}
}
