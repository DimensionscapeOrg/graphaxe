package gx.motion;

import gx.motion._internal.MotionTask;
import gx.utils.Stack;

/**
 * A callback a {@link Juggler} calls after a delay, once or every interval.
 */
class DelayedCall extends MotionTask
{
	private static var pool:Stack<DelayedCall> = new Stack();

	/** Called when the delay elapses. */
	public var callback(default, null):Void->Void;
	/** Time into the current cycle. */
	public var currentTime(default, null):Float = 0.0;
	/** Calls left, counting this one; `0` repeats for ever. */
	public var repeatCount:Int = 1;
	/** Seconds per cycle. */
	public var totalTime(default, null):Float = 0.0001;
	/** `true` once a call that doesn't repeat has made its call. */
	public var isComplete(get, never):Bool;

	private var pooled:Bool = false;

	/**
	 * @param callback What to call.
	 * @param delay Seconds before the call.
	 * @param repeatCount How many calls; `0` for ever.
	 */
	public function new(callback:Void->Void, delay:Float, repeatCount:Int = 1)
	{
		super();
		reset(callback, delay, repeatCount);
	}

	/** Reconfigures the call for reuse. */
	public function reset(callback:Void->Void, delay:Float, repeatCount:Int = 1):DelayedCall
	{
		this.callback = callback;
		totalTime = Math.max(delay, 0.0001);
		currentTime = 0.0;
		this.repeatCount = repeatCount < 0 ? 0 : repeatCount;
		tag = 0;
		return this;
	}

	/** Gives this call a tag, for {@link Juggler.removeTagged}. */
	public function tagged(value:Int):DelayedCall
	{
		tag = value;
		return this;
	}

	/** Advances the call by a time delta, outside a juggler. */
	public override function advanceTime(time:Float):Void
	{
		step(time);
	}

	/** Makes the current cycle's call now. */
	public function complete():Void
	{
		var rest = totalTime - currentTime;
		if (rest > 0.0) advanceTime(rest);
	}

	@:allow(gx.motion.Juggler)
	private override function __advanceManaged(time:Float):Bool
	{
		return !step(time);
	}

	@:allow(gx.motion.Juggler)
	private override function __recycleManaged():Void
	{
		if (!pooled) return;
		callback = null;
		currentTime = 0.0;
		repeatCount = 1;
		totalTime = 0.0001;
		tag = 0;
		pool.push(this);
	}

	/** Steps the call; `true` once its last call is made. */
	private function step(time:Float):Bool
	{
		var remaining = time;
		while (remaining > 0.0)
		{
			var rest = totalTime - currentTime;
			if (remaining < rest)
			{
				currentTime += remaining;
				return false;
			}

			remaining -= rest;
			currentTime = totalTime;

			if (repeatCount == 1)
			{
				if (callback != null) callback();
				return true;
			}

			if (callback != null) callback();
			// The callback may have stopped this call
			if (cancelled) return true;
			if (repeatCount > 1) repeatCount--;
			currentTime = 0.0;
		}
		return false;
	}

	private function get_isComplete():Bool
	{
		return repeatCount == 1 && currentTime >= totalTime;
	}

	@:allow(gx.motion.Juggler)
	private static function fromPool(callback:Void->Void, delay:Float, repeatCount:Int):DelayedCall
	{
		var call = pool.pop();
		if (call != null) call.reset(callback, delay, repeatCount);
		else call = new DelayedCall(callback, delay, repeatCount);
		call.pooled = true;
		return call;
	}
}
