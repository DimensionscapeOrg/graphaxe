package gx.ui;

import lime.ui.KeyCode;
import gx.display.Sprite;
import gx.events.Event;
import gx.events.KeyboardEvent;
import gx.events.Pointer;
import gx.events.PointerDeviceType;
import gx.events.PointerEvent;
import gx.events.PointerPhase;
import gx.events.ResizeEvent;
import gx.math.Point;
import gx.utils.Align;

/**
 * Button-backed picker control that opens a popup list of choices.
 *
 * The dropdown keeps keyboard focus on the control while closed and temporarily moves focus
 * to its popup list while open.
 *
 * @event Event.CHANGE Dispatched when the selected item changes.
 */
class DropDown<T> extends Control
{
	/** The collection of selectable items. */
	public var dataProvider(get, set):DataProvider<T>;
	/** Whether the popup list is currently open. */
	public var isOpen(get, never):Bool;
	/** Fixed row height used by the popup list. */
	public var itemHeight(get, set):Float;
	/** Factory used to create popup list renderers. */
	public var itemRendererFactory(get, set):Void->ListItemRenderer<T>;
	/** Optional item-to-label converter used by the button and popup rows. */
	public var labelFunction:T->String;
	/** Maximum number of visible popup rows before scrolling is enabled. */
	public var maxVisibleItems:Int = 6;
	/** Policy controlling whether the popup opens above or below the control. */
	public var openPolicy(get, set):DropDownOpenPolicy;
	/** Text shown when no item is currently selected. */
	public var prompt:String = "Select...";
	/** The selected item index, or `-1` when nothing is selected. */
	public var selectedIndex(get, set):Int;
	/** The selected data item, or `null` when nothing is selected. */
	public var selectedItem(get, never):T;

	@:allow(gx.ui.DefaultTheme)
	private var button:Button;
	private var dataProviderValue:DataProvider<T>;
	private var disposed:Bool = false;
	private var helperPoint:Point = new Point();
	private var itemHeightValue:Float = 34.0;
	private var itemRendererFactoryValue:Void->ListItemRenderer<T>;
	/** Whether the next release may end the press or the click that opened the popup, and so not be one to close it by. */
	private var ignoreNextStageRelease:Bool = false;
	/** Whether the popup opened in this frame: the stage may yet hear of the press that opened it. */
	private var justOpened:Bool = false;
	private var openValue:Bool = false;
	private var openPolicyValue:DropDownOpenPolicy = DropDownOpenPolicy.AUTO;
	@:allow(gx.ui.DefaultTheme)
	private var popupList:List<T>;
	private var selectedIndexValue:Int = -1;

	/**
	 * Creates a new dropdown.
	 *
	 * @param dataProvider Optional initial collection to display.
	 */
	public function new(?dataProvider:DataProvider<T>)
	{
		super();
		focusable = true;
		button = new Button("", false);
		button.focusable = false;
		button.contentAlign = Align.LEFT;
		button.iconPosition = Align.RIGHT;
		button.minWidth = 180.0;
		button.minHeight = 36.0;
		button.addEventListener(Event.TRIGGERED, onButtonTriggered);
		addChild(button);

		popupList = new List<T>();
		popupList.addEventListener(Event.TRIGGERED, onPopupListTriggered);
		popupList.addEventListener(KeyboardEvent.KEY_DOWN, onPopupListKeyDown);
		addEventListener(KeyboardEvent.KEY_DOWN, onKeyDownDropDown);

		this.dataProvider = dataProvider;
		applyCurrentTheme();
		invalidate();
	}

	/** @inheritDoc */
	public override function dispose():Void
	{
		if (disposed) return;
		disposed = true;
		// Ensure the popup is detached from the stage and its stage listeners are
		// removed before we tear anything down.
		close();
		removeEventListener(KeyboardEvent.KEY_DOWN, onKeyDownDropDown);
		if (dataProviderValue != null) dataProviderValue.removeEventListener(Event.CHANGE, onDataProviderChange);
		button.removeEventListener(Event.TRIGGERED, onButtonTriggered);
		// popupList is never a child of this DropDown (it is only parented to the
		// stage while open), so the container dispose path will not reach it.
		// Dispose it explicitly here. List.dispose() removes the dataProvider
		// CHANGE listener it installed via set_dataProvider, releasing that leak.
		popupList.removeEventListener(Event.TRIGGERED, onPopupListTriggered);
		popupList.removeEventListener(KeyboardEvent.KEY_DOWN, onPopupListKeyDown);
		popupList.dispose();
		// button is a child of this container and is disposed by the container
		// dispose path (removeChildren(0, -1, true)); do not dispose it here.
		super.dispose();
	}

	/** @inheritDoc */
	@:noCompletion
	@:dox(hide)
	public override function draw():Void
	{
		var activeTheme = getCurrentTheme();
		if (@:privateAccess popupList.__getAutomaticTheme() && popupList.theme != activeTheme)
		{
			popupList.theme = activeTheme;
		}

		setMeasuredSize(180.0, 36.0);
		button.enabled = enabled;
		button.setSize(getActualWidth(), getActualHeight());
		button.text = resolveButtonText();
		button.validate();
	}

	/** Opens the popup list if the control is on stage. */
	public function open():Void
	{
		if (openValue || stage == null) return;
		preparePopup();
		openValue = true;
		ignoreNextStageRelease = true;
		justOpened = true;
		stage.addChild(popupList);
		popupList.validate();
		positionPopup();
		addEventListener(Event.ENTER_FRAME, onFrameAfterOpening);
		stage.addEventListener(PointerEvent.POINTER, onStageTouch);
		stage.addEventListener(ResizeEvent.RESIZE, onStageResize);
		stage.focus = popupList;
	}

	/**
	 * Prepares the popup list offstage so its renderers and labels are ready before the first open.
	 */
	public function preparePopup():Void
	{
		validate();
		syncPopupList();
		popupList.validate();
	}

	/** Closes the popup list if it is currently open. */
	public function close():Void
	{
		if (!openValue) return;
		openValue = false;
		ignoreNextStageRelease = false;
		removeEventListener(Event.ENTER_FRAME, onFrameAfterOpening);
		if (popupList.parent != null) popupList.removeFromParent();
		if (stage != null)
		{
			stage.removeEventListener(PointerEvent.POINTER, onStageTouch);
			stage.removeEventListener(ResizeEvent.RESIZE, onStageResize);
			if (stage.focus == popupList) stage.focus = this;
		}
	}

	/** @inheritDoc */
	private override function onRemovedFromStage(event:Event):Void
	{
		// If the dropdown is removed from the stage while open, close() first so
		// the popup is detached and its stage POINTER/RESIZE listeners are removed
		// while `stage` is still reachable. Otherwise popupList would be orphaned
		// on the stage with live listeners.
		close();
		super.onRemovedFromStage(event);
	}

	private function resolveButtonText():String
	{
		var item = selectedItem;
		if (item == null) return prompt != null ? prompt : "";
		if (labelFunction != null) return labelFunction(item);
		return Std.string(item);
	}

	private function syncPopupList():Void
	{
		popupList.dataProvider = dataProviderValue;
		popupList.itemHeight = itemHeightValue;
		popupList.labelFunction = labelFunction;
		popupList.itemRendererFactory = itemRendererFactoryValue != null ? itemRendererFactoryValue : popupList.itemRendererFactory;
		popupList.selectedIndex = selectedIndexValue;
		popupList.enabled = enabled;
		popupList.width = getActualWidth();
		var itemCount = dataProviderValue != null ? dataProviderValue.length : 0;
		var visibleCount = Math.max(1, Math.min(maxVisibleItems, itemCount));
		popupList.height = Math.max(itemHeightValue, visibleCount * itemHeightValue + Math.max(0, visibleCount - 1) * popupList.gap);
	}

	private function positionPopup():Void
	{
		localToGlobal(0.0, getActualHeight(), helperPoint);
		var belowY = helperPoint.y;
		localToGlobal(0.0, -popupList.height, helperPoint);
		var aboveY = helperPoint.y;
		var popupHeight = popupList.height;
		var stageHeight = stage.stageHeight;
		var roomBelow = stageHeight - belowY;
		var roomAbove = aboveY + popupHeight;
		var y = belowY;

		switch (openPolicyValue)
		{
			case DropDownOpenPolicy.TOP:
				y = aboveY;
			case DropDownOpenPolicy.BOTTOM:
				y = belowY;
			case DropDownOpenPolicy.AUTO:
				if (popupHeight > roomBelow && roomAbove > roomBelow)
				{
					y = aboveY;
				}
		}

		localToGlobal(0.0, 0.0, helperPoint);
		popupList.x = helperPoint.x;
		popupList.y = clampPopupY(y, popupHeight, stageHeight);
	}

	private static inline function clampPopupY(value:Float, popupHeight:Float, stageHeight:Float):Float
	{
		var minY = 0.0;
		var maxY = Math.max(0.0, stageHeight - popupHeight);
		if (value < minY) return minY;
		if (value > maxY) return maxY;
		return value;
	}

	private function onButtonTriggered(_):Void
	{
		if (openValue) close();
		else open();
	}

	private function onPopupListTriggered(_):Void
	{
		selectedIndex = popupList.selectedIndex;
		close();
	}

	private function onFrameAfterOpening(_):Void
	{
		justOpened = false;
		removeEventListener(Event.ENTER_FRAME, onFrameAfterOpening);
	}

	private function onStageTouch(event:Event):Void
	{
		var pointerEvent:PointerEvent = cast event;
		if (!justOpened && pointerEvent.getPointer(stage, PointerPhase.BEGAN) != null) ignoreNextStageRelease = false;
		var pointer:Pointer = pointerEvent.getPointer(stage, PointerPhase.ENDED);
		if (pointer == null) return;
		if (pointer.deviceType == PointerDeviceType.MOUSE && pointer.button != 0) return;
		if (ignoreNextStageRelease)
		{
			ignoreNextStageRelease = false;
			return;
		}
		var hitButton = hitTest(pointer.globalX, pointer.globalY) != null;
		var hitPopup = popupList.hitTest(pointer.globalX, pointer.globalY) != null;
		if (!hitButton && !hitPopup) close();
	}

	private function onStageResize(_):Void
	{
		if (openValue) positionPopup();
	}

	private function onKeyDownDropDown(event:Event):Void
	{
		if (!enabled || !isFocused) return;
		var keyboardEvent:KeyboardEvent = cast event;
		if (openValue)
		{
			if (keyboardEvent.keyCode == KeyCode.ESCAPE)
			{
				close();
			}
			return;
		}

		var keyCode = keyboardEvent.keyCode;
		if (keyCode == KeyCode.SPACE || keyCode == KeyCode.RETURN || keyCode == KeyCode.NUMPAD_ENTER)
		{
			open();
			return;
		}

		var length = dataProviderValue != null ? dataProviderValue.length : 0;
		if (length == 0) return;
		switch (keyCode)
		{
			case KeyCode.UP:
				selectedIndex = selectedIndexValue < 0 ? length - 1 : Std.int(Math.max(0, selectedIndexValue - 1));
			case KeyCode.DOWN:
				selectedIndex = selectedIndexValue < 0 ? 0 : selectedIndexValue + 1;
			case KeyCode.HOME:
				selectedIndex = 0;
			case KeyCode.END:
				selectedIndex = length - 1;
			case KeyCode.PAGE_UP:
				selectedIndex = selectedIndexValue < 0 ? 0 : Std.int(Math.max(0, selectedIndexValue - Std.int(Math.max(1, maxVisibleItems))));
			case KeyCode.PAGE_DOWN:
				selectedIndex = selectedIndexValue < 0 ? 0 : selectedIndexValue + Std.int(Math.max(1, maxVisibleItems));
			default:
		}
	}

	private function onPopupListKeyDown(event:Event):Void
	{
		if (!openValue) return;
		var keyboardEvent:KeyboardEvent = cast event;
		var keyCode = keyboardEvent.keyCode;
		if (keyCode == KeyCode.RETURN || keyCode == KeyCode.NUMPAD_ENTER || keyCode == KeyCode.SPACE)
		{
			selectedIndex = popupList.selectedIndex;
			close();
			if (stage != null) stage.focus = this;
		}
		else if (keyCode == KeyCode.ESCAPE)
		{
			close();
			if (stage != null) stage.focus = this;
		}
	}

	private function onDataProviderChange(event:Event):Void
	{
		// As in a list, the selection stays on its item, and goes with it. The popup's list sees to its own.
		var change:DataProviderChange = event != null ? Std.downcast(event.data, DataProviderChange) : null;
		var nextIndex = DataProviderChange.followIndex(selectedIndexValue, change, dataProviderValue.length);
		var itemReplaced = change != null && change.kind == REPLACED && change.index == selectedIndexValue;
		if (nextIndex == selectedIndexValue && !itemReplaced) return;
		selectedIndexValue = nextIndex;
		button.text = resolveButtonText();
		dispatchEventWith(Event.CHANGE);
	}

	private function get_dataProvider():DataProvider<T>
	{
		return dataProviderValue;
	}

	private function set_dataProvider(value:DataProvider<T>):DataProvider<T>
	{
		if (dataProviderValue != null) dataProviderValue.removeEventListener(Event.CHANGE, onDataProviderChange);
		dataProviderValue = value;
		if (dataProviderValue != null) dataProviderValue.addEventListener(Event.CHANGE, onDataProviderChange);
		popupList.dataProvider = value;
		if (selectedIndexValue >= (value != null ? value.length : 0)) selectedIndexValue = -1;
		invalidate();
		return value;
	}

	private function get_itemHeight():Float
	{
		return itemHeightValue;
	}

	private function set_itemHeight(value:Float):Float
	{
		itemHeightValue = value > 0.0 ? value : 34.0;
		popupList.itemHeight = itemHeightValue;
		invalidate();
		return value;
	}

	private function get_itemRendererFactory():Void->ListItemRenderer<T>
	{
		return itemRendererFactoryValue;
	}

	private function set_itemRendererFactory(value:Void->ListItemRenderer<T>):Void->ListItemRenderer<T>
	{
		itemRendererFactoryValue = value;
		if (value != null) popupList.itemRendererFactory = value;
		return value;
	}

	private function get_selectedIndex():Int
	{
		return selectedIndexValue;
	}

	private function set_selectedIndex(value:Int):Int
	{
		var length = dataProviderValue != null ? dataProviderValue.length : 0;
		if (length == 0) value = -1;
		else
		{
			if (value < -1) value = -1;
			if (value >= length) value = length - 1;
		}
		if (selectedIndexValue == value)
		{
			button.text = resolveButtonText();
			popupList.selectedIndex = value;
			return value;
		}
		selectedIndexValue = value;
		button.text = resolveButtonText();
		popupList.selectedIndex = value;
		dispatchEventWith(Event.CHANGE);
		return value;
	}

	private function get_selectedItem():T
	{
		return dataProviderValue != null && selectedIndexValue >= 0 ? dataProviderValue.getItemAt(selectedIndexValue) : null;
	}

	private function get_openPolicy():DropDownOpenPolicy
	{
		return openPolicyValue;
	}

	private function set_openPolicy(value:DropDownOpenPolicy):DropDownOpenPolicy
	{
		if (!DropDownOpenPolicy.isValid(value)) value = DropDownOpenPolicy.AUTO;
		openPolicyValue = value;
		if (openValue) positionPopup();
		return value;
	}

	private function get_isOpen():Bool
	{
		return openValue;
	}

	private override function set_enabled(value:Bool):Bool
	{
		var result = super.set_enabled(value);
		button.enabled = result;
		popupList.enabled = result;
		if (!result)
		{
			close();
		}
		invalidate();
		return result;
	}
}
