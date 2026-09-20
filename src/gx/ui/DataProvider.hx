package gx.ui;

import gx.events.Event;
import gx.events.EventDispatcher;
import gx.ui.DataProviderChange.DataProviderChangeKind;

/**
 * Observable array-backed data provider used by list-style controls.
 *
 * @event Event.CHANGE Dispatched when the provider's item collection changes. Its `data` is a
 *   {@link DataProviderChange} describing the change.
 */
class DataProvider<T> extends EventDispatcher
{
	private var items:Array<T>;

	/** Number of items in the provider. */
	public var length(get, never):Int;

	/**
	 * Creates a data provider.
	 *
	 * @param items Optional initial items.
	 */
	public function new(?items:Array<T>)
	{
		super();
		this.items = items != null ? items.copy() : [];
	}

	/**
	 * Appends an item.
	 *
	 * @param item Item to add.
	 */
	public function addItem(item:T):Void
	{
		items.push(item);
		notifyChange(ADDED, items.length - 1);
	}

	/**
	 * Inserts an item at an index.
	 *
	 * @param item Item to insert.
	 * @param index Insertion index.
	 */
	public function addItemAt(item:T, index:Int):Void
	{
		if (index < 0) index = 0;
		if (index > items.length) index = items.length;
		items.insert(index, item);
		notifyChange(ADDED, index);
	}

	/**
	 * Returns an item by index.
	 *
	 * @param index Item index.
	 * @return Item, or `null` when out of range.
	 */
	public function getItemAt(index:Int):T
	{
		return index >= 0 && index < items.length ? items[index] : null;
	}

	/** Removes all items. */
	public function removeAll():Void
	{
		if (items.length == 0) return;
		items.resize(0);
		notifyChange(RESET, -1);
	}

	/**
	 * Removes and returns an item by index.
	 *
	 * @param index Item index.
	 * @return Removed item, or `null` when out of range.
	 */
	public function removeItemAt(index:Int):T
	{
		if (index < 0 || index >= items.length) return null;
		var item = items[index];
		items.splice(index, 1);
		notifyChange(REMOVED, index);
		return item;
	}

	/**
	 * Replaces the full item list.
	 *
	 * @param nextItems Replacement items.
	 */
	public function replaceAll(nextItems:Array<T>):Void
	{
		items = nextItems != null ? nextItems.copy() : [];
		notifyChange(RESET, -1);
	}

	/**
	 * Replaces an item at an index.
	 *
	 * @param index Item index.
	 * @param item Replacement item.
	 */
	public function setItemAt(index:Int, item:T):Void
	{
		if (index < 0 || index >= items.length) return;
		items[index] = item;
		notifyChange(REPLACED, index);
	}

	/** @return Shallow copy of the current items. */
	public function toArray():Array<T>
	{
		return items.copy();
	}

	private function notifyChange(kind:DataProviderChangeKind, index:Int):Void
	{
		dispatchEventWith(Event.CHANGE, false, new DataProviderChange(kind, index));
	}

	private function get_length():Int
	{
		return items.length;
	}
}
