package gx.motion;

import gx.events.Event;
import gx.motion._internal.MotionTask;

/**
 * Schedulable callback task managed by a {@link Juggler}.
 *
 * @event Event.REMOVE_FROM_JUGGLER Dispatched when the delayed call finishes and requests removal from its managing juggler.
 */
class DelayedCall extends MotionTask
{
	/** Callback invoked when the delay elapses. */
	public var callback(default, null):Dynamic;
	/** Current time accumulated within the active cycle. */
	public var currentTime(default, null):Float = 0.0;
	/** Remaining repeat count. `0` repeats forever. */
	public var repeatCount:Int = 1;
	/** Duration of a single delay cycle in seconds. */
	public var totalTime(default, null):Float = 0.0001;
	/** Positional arguments passed to `callback`. */
	public var arguments(default, null):Array<Dynamic>;

	private static var emptyArguments:Array<Dynamic> = [];
	private static var pool:Array<DelayedCall> = [];

	/**
	 * Creates a new delayed callback task.
	 *
	 * @param callback Callback to invoke.
	 * @param delay Delay in seconds before the callback fires.
	 * @param args Optional callback arguments.
	 */
	public function new(callback:Dynamic, delay:Float, ?args:Array<Dynamic>)
	{
		super();
		reset(callback, delay, args);
	}

	/**
	 * Reconfigures the delayed call for reuse.
	 *
	 * @param callback Callback to invoke.
	 * @param delay Delay in seconds before the callback fires.
	 * @param args Optional callback arguments.
	 * @return This delayed call for chaining.
	 */
	public function reset(callback:Dynamic, delay:Float, ?args:Array<Dynamic>):DelayedCall
	{
		this.callback = callback;
		this.totalTime = Math.max(delay, 0.0001);
		this.currentTime = 0.0;
		this.repeatCount = 1;
		this.arguments = args != null ? args : emptyArguments;
		this.cancelled = false;
		return this;
	}

	/**
	 * Advances the delayed call by a time delta.
	 *
	 * @param time Seconds to advance.
	 */
	public override function advanceTime(time:Float):Void
	{
		step(time);
	}

	@:allow(gx.motion.Juggler)
	private override function __advanceManaged(time:Float):Bool
	{
		return !step(time);
	}

	@:allow(gx.motion.Juggler)
	private override function __recycleManaged():Void
	{
		DelayedCall.toPool(this);
	}

	private function step(time:Float):Bool
	{
		var remaining = time;
		while (remaining > 0.0)
		{
			var restTime = totalTime - currentTime;
			if (remaining < restTime)
			{
				currentTime += remaining;
				return false;
			}

			remaining -= restTime;
			currentTime = totalTime;

			if (repeatCount == 0 || repeatCount > 1)
			{
				if (callback != null) invokeCallback(callback, arguments);
				// A callback may have removed/cancelled this call from its juggler
				// mid-step; mirror Tween's drain-loop re-check so we never re-invoke
				// the callback for a call that is no longer managed.
				if (cancelled) return true;
				if (repeatCount > 0) repeatCount--;
				currentTime = 0.0;
				continue;
			}
			else
			{
				var localCallback = callback;
				var localArgs = arguments;
				dispatchEventWith(Event.REMOVE_FROM_JUGGLER);
				if (localCallback != null) invokeCallback(localCallback, localArgs);
				return true;
			}
		}

		return false;
	}

	/** Completes the current cycle immediately. */
	public function complete():Void
	{
		var restTime = totalTime - currentTime;
		if (restTime > 0.0) advanceTime(restTime);
	}

	/** Returns `true` when a non-repeating call has finished its only cycle. */
	public var isComplete(get, never):Bool;

	private function get_isComplete():Bool
	{
		return repeatCount == 1 && currentTime >= totalTime;
	}

	@:allow(gx.motion.Juggler)
	private static function fromPool(callback:Dynamic, delay:Float, ?args:Array<Dynamic>):DelayedCall
	{
		if (pool.length > 0)
		{
			return pool.pop().reset(callback, delay, args);
		}

		return new DelayedCall(callback, delay, args);
	}

	@:allow(gx.motion.Juggler)
	private static function toPool(delayedCall:DelayedCall):Void
	{
		if (delayedCall == null) return;

		delayedCall.callback = null;
		delayedCall.arguments = emptyArguments;
		delayedCall.currentTime = 0.0;
		delayedCall.repeatCount = 1;
		delayedCall.totalTime = 0.0001;
		delayedCall.cancelled = false;
		delayedCall.removeEventListeners();
		pool.push(delayedCall);
	}

	private static inline function invokeCallback(callback:Dynamic, arguments:Array<Dynamic>):Void
	{
		switch (arguments != null ? arguments.length : 0)
		{
			case 0:
				callback();
			case 1:
				callback(arguments[0]);
			case 2:
				callback(arguments[0], arguments[1]);
			case 3:
				callback(arguments[0], arguments[1], arguments[2]);
			default:
				Reflect.callMethod(callback, callback, arguments);
		}
	}
}
