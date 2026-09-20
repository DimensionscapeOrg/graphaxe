package gx.ui;

import lime.ui.KeyCode;
import gx.events.Event;
import gx.events.KeyboardEvent;
import gx.ui.DataProviderChange.DataProviderChangeKind;

/**
 * Horizontal strip of mutually exclusive toggle buttons.
 *
 * @event Event.CHANGE Dispatched when the selected tab changes.
 */
class TabBar<T> extends Control
{
	/** Factory used to create buttons for each tab item. */
	public var buttonFactory:Void->Button;
	/** The collection of items displayed by the tab bar. */
	public var dataProvider(get, set):DataProvider<T>;
	/** Horizontal spacing between adjacent buttons. */
	public var gap:Float = 6.0;
	/** Optional item-to-label converter used for button text. */
	public var labelFunction:T->String;
	/** Currently selected tab index. */
	public var selectedIndex(get, set):Int;
	/** Currently selected tab item, or `null` when nothing is selected. */
	public var selectedItem(get, never):T;

	private var buttons:Array<Button> = [];
	private var dataProviderValue:DataProvider<T>;
	private var group:ComponentGroup<Button> = new ComponentGroup();
	private var selectedIndexValue:Int = -1;
	// Set while buttons are rebuilt: re-adding them makes the group select its first button, which is not a choice.
	private var rebuildingButtons:Bool = false;

	/**
	 * Creates a new tab bar.
	 *
	 * @param dataProvider Optional initial collection of tab items.
	 */
	public function new(?dataProvider:DataProvider<T>)
	{
		super();
		focusable = true;
		group.requireSelection = true;
		group.allowDeselect = false;
		group.addEventListener(Event.CHANGE, onGroupChange);
		addEventListener(KeyboardEvent.KEY_DOWN, onKeyDownTabBar);
		this.dataProvider = dataProvider;
		applyCurrentTheme();
		invalidate();
	}

	/** @inheritDoc */
	public override function dispose():Void
	{
		removeEventListener(KeyboardEvent.KEY_DOWN, onKeyDownTabBar);
		group.removeEventListener(Event.CHANGE, onGroupChange);
		if (dataProviderValue != null) dataProviderValue.removeEventListener(Event.CHANGE, onDataProviderChange);
		super.dispose();
	}

	/** @inheritDoc */
	public override function applyCurrentTheme():Void
	{
		super.applyCurrentTheme();
		resetButtonsForTheme();
	}

	/** @inheritDoc */
	@:noCompletion
	@:dox(hide)
	public override function draw():Void
	{
		rebuildButtonsIfNeeded();

		var count = buttons.length;
		var totalGap = count > 1 ? gap * (count - 1) : 0.0;
		var maxButtonWidth = 0.0;
		var maxButtonHeight = 0.0;

		for (button in buttons)
		{
			button.validate();
			if (button.width > maxButtonWidth) maxButtonWidth = button.width;
			if (button.height > maxButtonHeight) maxButtonHeight = button.height;
		}

		var measuredWidth = hasExplicitWidth() ? getExplicitWidth() : (count * maxButtonWidth + totalGap);
		var measuredHeight = hasExplicitHeight() ? getExplicitHeight() : maxButtonHeight;
		setMeasuredSize(Math.max(0.0, measuredWidth), Math.max(0.0, measuredHeight));

		var buttonWidth = count > 0 && hasExplicitWidth() ? (getActualWidth() - totalGap) / count : maxButtonWidth;
		var xPosition = 0.0;
		for (button in buttons)
		{
			button.enabled = enabled;
			button.setSize(buttonWidth, getActualHeight());
			button.x = xPosition;
			button.y = 0.0;
			xPosition += buttonWidth + gap;
		}
	}

	private function rebuildButtonsIfNeeded():Void
	{
		var targetCount = dataProviderValue != null ? dataProviderValue.length : 0;
		if (buttons.length == targetCount)
		{
			for (index in 0...buttons.length)
			{
				buttons[index].text = itemToLabel(dataProviderValue.getItemAt(index));
			}
			group.selectedIndex = selectedIndexValue;
			return;
		}

		rebuildingButtons = true;
		removeChildren(0, -1, true);
		group.removeAll();
		buttons.resize(0);

		for (index in 0...targetCount)
		{
			var button = buttonFactory != null ? buttonFactory() : new Button();
			button.focusable = false;
			button.toggle = true;
			button.text = itemToLabel(dataProviderValue.getItemAt(index));
			addChild(button);
			buttons.push(button);
			group.addItem(button);
		}

		group.selectedIndex = selectedIndexValue >= 0 ? Std.int(Math.min(selectedIndexValue, targetCount - 1)) : (targetCount > 0 ? 0 : -1);
		rebuildingButtons = false;
		onGroupChange(null);
	}

	private function resetButtonsForTheme():Void
	{
		if (buttons.length == 0) return;
		rebuildingButtons = true;
		group.removeAll();
		removeChildren(0, -1, true);
		buttons.resize(0);
		rebuildingButtons = false;
		invalidate();
	}

	private function itemToLabel(item:T):String
	{
		if (labelFunction != null) return labelFunction(item);
		return item != null ? Std.string(item) : "";
	}

	private function onGroupChange(_):Void
	{
		if (rebuildingButtons || selectedIndexValue == group.selectedIndex) return;
		selectedIndexValue = group.selectedIndex;
		dispatchEventWith(Event.CHANGE);
	}

	private function onDataProviderChange(event:Event):Void
	{
		// Keep the selected tab on its item when tabs move. A tab bar always has a selection, so when the selected item
		// goes away, the tab that takes its place is selected.
		var change:DataProviderChange = event != null ? Std.downcast(event.data, DataProviderChange) : null;
		var length = dataProviderValue != null ? dataProviderValue.length : 0;
		var nextIndex = DataProviderChange.followIndex(selectedIndexValue, change, length);
		if (nextIndex < 0 && selectedIndexValue >= 0 && length > 0)
			nextIndex = change != null && change.kind == REMOVED ? Std.int(Math.min(selectedIndexValue, length - 1)) : 0;
		if (nextIndex != selectedIndexValue)
		{
			selectedIndexValue = nextIndex;
			dispatchEventWith(Event.CHANGE);
		}
		invalidate();
	}

	private function onKeyDownTabBar(event:Event):Void
	{
		if (!enabled || !isFocused || buttons.length == 0) return;
		var keyboardEvent:KeyboardEvent = cast event;
		switch (keyboardEvent.keyCode)
		{
			case KeyCode.LEFT:
				selectedIndex = selectedIndexValue <= 0 ? 0 : selectedIndexValue - 1;
			case KeyCode.RIGHT:
				selectedIndex = selectedIndexValue >= buttons.length - 1 ? buttons.length - 1 : selectedIndexValue + 1;
			case KeyCode.HOME:
				selectedIndex = 0;
			case KeyCode.END:
				selectedIndex = buttons.length - 1;
			default:
		}
	}

	private function get_dataProvider():DataProvider<T>
	{
		return dataProviderValue;
	}

	private function set_dataProvider(value:DataProvider<T>):DataProvider<T>
	{
		if (dataProviderValue == value) return value;
		if (dataProviderValue != null) dataProviderValue.removeEventListener(Event.CHANGE, onDataProviderChange);
		dataProviderValue = value;
		if (dataProviderValue != null) dataProviderValue.addEventListener(Event.CHANGE, onDataProviderChange);
		invalidate();
		return value;
	}

	private function get_selectedIndex():Int
	{
		return selectedIndexValue;
	}

	private function set_selectedIndex(value:Int):Int
	{
		if (buttons.length == 0)
		{
			// Not built yet: keep the index for the first build.
			var length = dataProviderValue != null ? dataProviderValue.length : 0;
			var nextIndex = length == 0 || value < 0 ? -1 : (value >= length ? length - 1 : value);
			if (nextIndex != selectedIndexValue)
			{
				selectedIndexValue = nextIndex;
				dispatchEventWith(Event.CHANGE);
			}
			return selectedIndexValue;
		}
		group.selectedIndex = value;
		selectedIndexValue = group.selectedIndex;
		return selectedIndexValue;
	}

	private function get_selectedItem():T
	{
		return dataProviderValue != null && selectedIndexValue >= 0 ? dataProviderValue.getItemAt(selectedIndexValue) : null;
	}

	private override function set_enabled(value:Bool):Bool
	{
		var result = super.set_enabled(value);
		for (button in buttons)
		{
			button.enabled = result;
		}
		invalidate();
		return result;
	}
}
