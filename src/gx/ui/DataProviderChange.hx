package gx.ui;

/**
 * What changed in a {@link DataProvider}. It is the `data` of the provider's `Event.CHANGE`, so controls can keep
 * their selection on the same item when rows move.
 */
class DataProviderChange
{
	/** How the items changed. */
	public var kind(default, null):DataProviderChangeKind;

	/** Index of the affected item; -1 for a reset. */
	public var index(default, null):Int;

	/**
	 * Creates a change record.
	 *
	 * @param kind How the items changed.
	 * @param index Index of the affected item, or -1 for a reset.
	 */
	public function new(kind:DataProviderChangeKind, index:Int)
	{
		this.kind = kind;
		this.index = index;
	}

	/**
	 * Where a selected index ends up after a change: it follows its item when rows are added or removed before it,
	 * and becomes -1 when its item is removed or the items are reset.
	 *
	 * @param selectedIndex The selected index before the change, or -1.
	 * @param change The change, or `null` when unknown (then only an index past the end is cleared).
	 * @param length The number of items after the change.
	 * @return The selected index after the change, or -1.
	 */
	public static function followIndex(selectedIndex:Int, change:DataProviderChange, length:Int):Int
	{
		if (selectedIndex < 0) return -1;
		var index = selectedIndex;
		if (change != null)
		{
			switch (change.kind)
			{
				case ADDED:
					if (change.index <= index) index++;
				case REMOVED:
					if (change.index == index) index = -1;
					else if (change.index < index) index--;
				case RESET:
					index = -1;
				case REPLACED:
			}
		}
		return index < length ? index : -1;
	}
}

/** How the items of a {@link DataProvider} changed. */
enum abstract DataProviderChangeKind(String) to String
{
	/** An item was inserted at `index`. */
	var ADDED = "added";

	/** The item at `index` was removed. */
	var REMOVED = "removed";

	/** The item at `index` was replaced by another. */
	var REPLACED = "replaced";

	/** All items were removed or replaced. */
	var RESET = "reset";
}
