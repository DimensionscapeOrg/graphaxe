package gx.events._internal;

/**
 * Copy-on-write listener bucket optimized for the common zero/one-listener cases.
 */
class ListenerBucket
{
	public var single:Dynamic = null;
	public var many:Array<Dynamic> = null;
	public var dispatchDepth:Int = 0;

	public function new() {}

	public inline function isEmpty():Bool
	{
		return single == null && (many == null || many.length == 0);
	}

	public inline function count():Int
	{
		return many != null ? many.length : (single != null ? 1 : 0);
	}

	public inline function beginDispatch():Void
	{
		dispatchDepth++;
	}

	public inline function endDispatch():Void
	{
		dispatchDepth--;
	}

	public function has(listener:Dynamic):Bool
	{
		if (listener == null) return false;
		if (many != null) return many.indexOf(listener) != -1;
		return single == listener;
	}

	public function add(listener:Dynamic, dedupe:Bool):Bool
	{
		if (listener == null) return false;

		if (many != null)
		{
			var list = writableMany();
			if (dedupe && list.indexOf(listener) != -1) return false;
			list.push(listener);
			return true;
		}

		if (single == null)
		{
			single = listener;
			return true;
		}

		if (dedupe && single == listener) return false;

		many = [single, listener];
		single = null;
		return true;
	}

	public function prepend(listener:Dynamic, dedupe:Bool):Bool
	{
		if (listener == null) return false;

		if (many != null)
		{
			var list = writableMany();
			if (dedupe && list.indexOf(listener) != -1) return false;
			list.unshift(listener);
			return true;
		}

		if (single == null)
		{
			single = listener;
			return true;
		}

		if (dedupe && single == listener) return false;

		many = [listener, single];
		single = null;
		return true;
	}

	public function remove(listener:Dynamic):Bool
	{
		if (listener == null) return false;

		if (many != null)
		{
			var list = writableMany();
			var index = list.indexOf(listener);
			if (index == -1) return false;

			list.splice(index, 1);
			collapse(list);
			return true;
		}

		if (single != listener) return false;
		single = null;
		return true;
	}

	public function clear():Void
	{
		single = null;
		many = dispatchDepth > 0 && many != null ? [] : null;
	}

	private inline function writableMany():Array<Dynamic>
	{
		if (many == null) many = [];
		else if (dispatchDepth > 0) many = many.copy();
		return many;
	}

	private inline function collapse(list:Array<Dynamic>):Void
	{
		if (list.length == 0)
		{
			many = null;
			single = null;
		}
		else if (list.length == 1)
		{
			single = list[0];
			many = null;
		}
	}
}
