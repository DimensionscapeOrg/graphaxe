package gx.assets._internal;

/**
 * How a load tells those who asked for it. What their `onComplete` throws is not a failed load: it goes to their `onError`,
 * or on up without one, and no other file is tried and nothing is let go of for it.
 *
 * Only what an app calls guards the callback it is given. The loads underneath let everything through, else an error
 * nobody listens for would end at the first of them.
 */
@:dox(hide)
class LoadCallback
{
	/** `onComplete` with what it throws told to `onError`. */
	public static function guard<T>(onComplete:T->Void, onError:Dynamic->Void):T->Void
	{
		if (onComplete == null) return function(_:T) {};
		if (onError == null) return onComplete;
		return function(value:T)
		{
			try onComplete(value) catch (error:Dynamic) onError(error);
		};
	}

	/** Tells each of those who wait. What one of them throws doesn't keep it from the others, and passes once all were told. */
	public static function tellEach<T>(waiting:Array<T>, tell:T->Void):Void
	{
		var thrown = false;
		var first:Dynamic = null;
		for (one in waiting)
		{
			try tell(one) catch (error:Dynamic)
			{
				if (!thrown) first = error;
				thrown = true;
			}
		}
		if (thrown) throw first;
	}
}
