package gx.ui;

import gx.events.Event;
import gx.events.EventDispatcher;

/**
 * Utility that keeps a set of toggle controls synchronized as a single-selection group.
 *
 * @event Event.CHANGE Dispatched when the group's selected item changes.
 */
class ComponentGroup<T:IToggleControl> extends EventDispatcher
{
	/** Whether the active item may be deselected back to `-1`. */
	public var allowDeselect:Bool = true;
	/** Whether the group must always keep one item selected when possible. */
	public var requireSelection:Bool = false;
	/** The selected item index, or `-1` when nothing is selected. */
	public var selectedIndex(get, set):Int;
	/** The selected item instance, or `null` when nothing is selected. */
	public var selectedItem(get, never):T;

	private var items:Array<T> = [];
	private var selectedIndexValue:Int = -1;
	private var syncing:Bool = false;

	/** Creates a new empty component group. */
	public function new()
	{
		super();
	}

	/**
	 * Adds an item to the group.
	 *
	 * @param item The item to add.
	 * @return The added item.
	 */
	public function addItem(item:T):T
	{
		if (item == null || items.indexOf(item) != -1) return item;
		items.push(item);
		var dispatcher:EventDispatcher = cast item;
		dispatcher.addEventListener(Event.CHANGE, onItemChange);
		if (Std.isOfType(item, Button))
		{
			var button:Button = cast item;
			button.toggle = true;
		}
		if (item.selected)
		{
			selectedIndex = items.length - 1;
		}
		else if (requireSelection && selectedIndexValue == -1)
		{
			selectedIndex = 0;
		}
		return item;
	}

	/** Removes all items from the group and clears the current selection. */
	public function removeAll():Void
	{
		for (item in items)
		{
			var dispatcher:EventDispatcher = cast item;
			dispatcher.removeEventListener(Event.CHANGE, onItemChange);
		}
		items.resize(0);
		selectedIndexValue = -1;
	}

	/**
	 * Removes a single item from the group.
	 *
	 * @param item The item to remove.
	 * @return The removed item.
	 */
	public function removeItem(item:T):T
	{
		var index = items.indexOf(item);
		if (index == -1) return item;
		var dispatcher:EventDispatcher = cast item;
		dispatcher.removeEventListener(Event.CHANGE, onItemChange);
		items.splice(index, 1);
		if (index == selectedIndexValue)
		{
			selectedIndexValue = -1;
			if (requireSelection && items.length > 0) selectedIndex = 0;
			else dispatchEventWith(Event.CHANGE);
		}
		else if (index < selectedIndexValue)
		{
			selectedIndexValue--;
		}
		return item;
	}

	/** @return Whether the item is in this group. */
	public function hasItem(item:T):Bool
	{
		return items.indexOf(item) != -1;
	}

	/** Returns a snapshot of the current items in insertion order. */
	public function getItems():Array<T>
	{
		return items.copy();
	}

	private function onItemChange(event:Event):Void
	{
		if (syncing) return;

		var item:T = cast event.currentTarget;
		var index = items.indexOf(item);
		if (index == -1) return;

		if (item.selected)
		{
			selectedIndex = index;
		}
		else if (selectedIndexValue == index)
		{
			if (requireSelection || !allowDeselect)
			{
				syncing = true;
				item.selected = true;
				syncing = false;
			}
			else
			{
				selectedIndex = -1;
			}
		}
	}

	private function get_selectedIndex():Int
	{
		return selectedIndexValue;
	}

	private function set_selectedIndex(value:Int):Int
	{
		if (items.length == 0)
		{
			selectedIndexValue = -1;
			return -1;
		}

		if (value < -1) value = -1;
		if (value >= items.length) value = items.length - 1;
		if ((requireSelection || !allowDeselect) && value == -1) value = 0;
		if (selectedIndexValue == value)
		{
			syncSelection();
			return value;
		}

		selectedIndexValue = value;
		syncSelection();
		dispatchEventWith(Event.CHANGE);
		return value;
	}

	private function syncSelection():Void
	{
		syncing = true;
		for (index in 0...items.length)
		{
			items[index].selected = index == selectedIndexValue;
		}
		syncing = false;
	}

	private function get_selectedItem():T
	{
		return selectedIndexValue >= 0 && selectedIndexValue < items.length ? items[selectedIndexValue] : null;
	}
}
