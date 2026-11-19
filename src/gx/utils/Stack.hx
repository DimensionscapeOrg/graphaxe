package gx.utils;

/**
 * Last in, first out, over an array that never shrinks: for pools and work lists that empty and refill every frame.
 *
 * `Array.pop` on hxcpp gives the array's storage back once it falls under a quarter full, so a pool that empties
 * and refills each frame frees and allocates its buffer over and over. A `Stack` keeps its storage and its count,
 * and `pop` lets go of the item it hands back, so a spare kept here holds nothing alive.
 */
@:generic
final class Stack<T>
{
	/** How many items are held. */
	public var length(default, null):Int = 0;
	/** `true` while nothing is held. */
	public var isEmpty(get, never):Bool;

	private var items:Array<Null<T>> = [];

	public function new() {}

	public inline function push(item:T):Void
	{
		if (length < items.length) items[length] = item;
		else items.push(item);
		length++;
	}

	/** The last item pushed, taken off; `null` when empty. */
	public inline function pop():Null<T>
	{
		if (length == 0) return null;
		var item = items[--length];
		items[length] = null;
		return item;
	}

	/** The item at `index`, `0` the first pushed; unchecked. */
	public inline function get(index:Int):Null<T>
	{
		return items[index];
	}

	/** Lets go of every item, keeping the storage. */
	public function clear():Void
	{
		for (index in 0...length) items[index] = null;
		length = 0;
	}

	private inline function get_isEmpty():Bool
	{
		return length == 0;
	}
}
