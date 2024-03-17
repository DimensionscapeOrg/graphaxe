package gx.events._internal;

import gx.events.Event;
import haxe.Constraints.Function;

private typedef UntypedEventListener = Event->Void;

/**
 * Internal listener registry with copy-on-write dispatch safety and single-listener fast paths.
 */
class ListenerCore
{
	private var buckets:Map<String, ListenerBucket>;

	public function new() {}

	public function add(key:String, listener:Dynamic, dedupe:Bool):Bool
	{
		if (key == null || listener == null) return false;
		ensureBucket(key).add(listener, dedupe);
		return true;
	}

	public function prepend(key:String, listener:Dynamic, dedupe:Bool):Bool
	{
		if (key == null || listener == null) return false;
		ensureBucket(key).prepend(listener, dedupe);
		return true;
	}

	public function remove(key:String, listener:Dynamic):Bool
	{
		if (buckets == null || key == null || listener == null) return false;

		var bucket = buckets.get(key);
		if (bucket == null) return false;

		var removed = bucket.remove(listener);
		if (removed && bucket.isEmpty()) buckets.remove(key);
		return removed;
	}

	public function clear(?key:String):Void
	{
		if (buckets == null) return;

		if (key == null)
		{
			for (bucket in buckets)
			{
				bucket.clear();
			}
			buckets = null;
			return;
		}

		var bucket = buckets.get(key);
		if (bucket != null)
		{
			bucket.clear();
			buckets.remove(key);
		}
	}

	public inline function has(key:String):Bool
	{
		if (buckets == null || key == null) return false;
		var bucket = buckets.get(key);
		return bucket != null && !bucket.isEmpty();
	}

	public function dispatchEvent(key:String, event:Event, currentTarget:Dynamic):Bool
	{
		var bucket = getBucket(key);
		if (bucket == null) return false;

		event.setCurrentTarget(currentTarget);

		if (bucket.single != null)
		{
			var listener:UntypedEventListener = cast bucket.single;
			listener(event);
			return true;
		}

		var listeners:Array<UntypedEventListener> = cast bucket.many;
		bucket.beginDispatch();
		try
		{
			for (listener in listeners)
			{
				listener(event);
				if (event.get_stopsImmediatePropagation()) break;
			}
		}
		catch (error:Dynamic)
		{
			bucket.endDispatch();
			throw error;
		}
		bucket.endDispatch();
		return true;
	}

	public function dispatch0(key:String):Bool
	{
		var bucket = getBucket(key);
		if (bucket == null) return false;

		if (bucket.single != null)
		{
			var listener:Void->Void = cast bucket.single;
			listener();
			return true;
		}

		var listeners:Array<Void->Void> = cast bucket.many;
		bucket.beginDispatch();
		try
		{
			for (listener in listeners)
			{
				listener();
			}
		}
		catch (error:Dynamic)
		{
			bucket.endDispatch();
			throw error;
		}
		bucket.endDispatch();
		return true;
	}

	public function dispatch1<T1>(key:String, a:T1):Bool
	{
		var bucket = getBucket(key);
		if (bucket == null) return false;

		if (bucket.single != null)
		{
			var listener:T1->Void = cast bucket.single;
			listener(a);
			return true;
		}

		var listeners:Array<T1->Void> = cast bucket.many;
		bucket.beginDispatch();
		try
		{
			for (listener in listeners)
			{
				listener(a);
			}
		}
		catch (error:Dynamic)
		{
			bucket.endDispatch();
			throw error;
		}
		bucket.endDispatch();
		return true;
	}

	public function dispatch2<T1, T2>(key:String, a:T1, b:T2):Bool
	{
		var bucket = getBucket(key);
		if (bucket == null) return false;

		if (bucket.single != null)
		{
			var listener:T1->T2->Void = cast bucket.single;
			listener(a, b);
			return true;
		}

		var listeners:Array<T1->T2->Void> = cast bucket.many;
		bucket.beginDispatch();
		try
		{
			for (listener in listeners)
			{
				listener(a, b);
			}
		}
		catch (error:Dynamic)
		{
			bucket.endDispatch();
			throw error;
		}
		bucket.endDispatch();
		return true;
	}

	public function dispatch3<T1, T2, T3>(key:String, a:T1, b:T2, c:T3):Bool
	{
		var bucket = getBucket(key);
		if (bucket == null) return false;

		if (bucket.single != null)
		{
			var listener:T1->T2->T3->Void = cast bucket.single;
			listener(a, b, c);
			return true;
		}

		var listeners:Array<T1->T2->T3->Void> = cast bucket.many;
		bucket.beginDispatch();
		try
		{
			for (listener in listeners)
			{
				listener(a, b, c);
			}
		}
		catch (error:Dynamic)
		{
			bucket.endDispatch();
			throw error;
		}
		bucket.endDispatch();
		return true;
	}

	public function dispatch4<T1, T2, T3, T4>(key:String, a:T1, b:T2, c:T3, d:T4):Bool
	{
		var bucket = getBucket(key);
		if (bucket == null) return false;

		if (bucket.single != null)
		{
			var listener:T1->T2->T3->T4->Void = cast bucket.single;
			listener(a, b, c, d);
			return true;
		}

		var listeners:Array<T1->T2->T3->T4->Void> = cast bucket.many;
		bucket.beginDispatch();
		try
		{
			for (listener in listeners)
			{
				listener(a, b, c, d);
			}
		}
		catch (error:Dynamic)
		{
			bucket.endDispatch();
			throw error;
		}
		bucket.endDispatch();
		return true;
	}

	public function dispatch5<T1, T2, T3, T4, T5>(key:String, a:T1, b:T2, c:T3, d:T4, e:T5):Bool
	{
		var bucket = getBucket(key);
		if (bucket == null) return false;

		if (bucket.single != null)
		{
			var listener:T1->T2->T3->T4->T5->Void = cast bucket.single;
			listener(a, b, c, d, e);
			return true;
		}

		var listeners:Array<T1->T2->T3->T4->T5->Void> = cast bucket.many;
		bucket.beginDispatch();
		try
		{
			for (listener in listeners)
			{
				listener(a, b, c, d, e);
			}
		}
		catch (error:Dynamic)
		{
			bucket.endDispatch();
			throw error;
		}
		bucket.endDispatch();
		return true;
	}

	public function dispatchUntyped(key:String, owner:Dynamic, args:Array<Dynamic>):Bool
	{
		var bucket = getBucket(key);
		if (bucket == null) return false;

		if (bucket.single != null)
		{
			Reflect.callMethod(owner, cast bucket.single, args);
			return true;
		}

		var listeners:Array<Function> = cast bucket.many;
		bucket.beginDispatch();
		try
		{
			for (listener in listeners)
			{
				Reflect.callMethod(owner, listener, args);
			}
		}
		catch (error:Dynamic)
		{
			bucket.endDispatch();
			throw error;
		}
		bucket.endDispatch();
		return true;
	}

	private inline function getBucket(key:String):ListenerBucket
	{
		if (buckets == null || key == null) return null;
		var bucket = buckets.get(key);
		return bucket != null && !bucket.isEmpty() ? bucket : null;
	}

	private inline function ensureBucket(key:String):ListenerBucket
	{
		if (buckets == null) buckets = new Map();

		var bucket = buckets.get(key);
		if (bucket == null)
		{
			bucket = new ListenerBucket();
			buckets.set(key, bucket);
		}

		return bucket;
	}
}
