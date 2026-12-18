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
	/** Whether the current cycle's call was made. */
	private var called:Bool = false;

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
		called = false;
		this.repeatCount = repeatCount < 0 ? 0 : repeatCount;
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
		if (rest <= 0.0) return;
		// The callback may stop this call, and its object then be running another one: only the same handle is still ours
		var running = handle;
		if (step(rest) && running != MotionHandle.NONE && handle == running) juggler.__end(this, true);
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
		called = false;
		repeatCount = 1;
		totalTime = 0.0001;
		pool.push(this);
	}

	private function startNextCycle():Void
	{
		if (repeatCount > 1) repeatCount--;
		currentTime = 0.0;
		called = false;
	}

	/** Steps the call; `true` once its last call is made. */
	private function step(time:Float):Bool
	{
		var remaining = time;
		while (remaining > 0.0)
		{
			// The callback threw in an earlier step: the call was made all the same, so this cycle is over
			if (called)
			{
				if (repeatCount == 1) return true;
				startNextCycle();
			}

			var rest = totalTime - currentTime;
			if (remaining < rest)
			{
				currentTime += remaining;
				return false;
			}

			remaining -= rest;
			currentTime = totalTime;
			called = true;

			if (repeatCount == 1)
			{
				if (callback != null) callback();
				return true;
			}

			var running = handle;
			if (callback != null) callback();
			// The callback may have stopped this call, and its object may be running another one by now
			if (cancelled || handle != running) return true;
			startNextCycle();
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
