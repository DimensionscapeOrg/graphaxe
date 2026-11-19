package gx.motion.scheduler;

import gx.motion.DelayedCall;
import gx.motion.IAdvanceable;
import gx.motion.Juggler;
import gx.motion.MotionHandle;
import gx.motion.tween.Ease;
import gx.motion.tween.Tween;
import gx.motion.tween.Tweenable;

/**
 * Independent clock and scheduling domain layered above a {@link Juggler}.
 */
class TimeDomain implements IAdvanceable
{
	private static inline var DEFAULT_FIXED_STEP:Float = 1.0 / 60.0;

	public var id(default, null):TimeDomainID;
	public var juggler(default, null):Juggler;
	public var localTime(default, null):Float = 0.0;
	public var maxFixedStepsPerAdvance:Int = 8;
	public var mode(default, null):TimeDomainMode = TimeDomainMode.VARIABLE;
	public var paused:Bool = false;

	private var accumulator:Float = 0.0;
	private var sharedDomain:Bool = false;
	private var stepSize:Float = DEFAULT_FIXED_STEP;

	public function new(id:TimeDomainID, juggler:Juggler, sharedDomain:Bool = false)
	{
		this.id = id;
		this.juggler = juggler != null ? juggler : new Juggler();
		this.sharedDomain = sharedDomain;
	}

	public var scale(get, set):Float;

	public function fixed(stepSeconds:Float, maxStepsPerAdvance:Int = 8):TimeDomain
	{
		mode = TimeDomainMode.FIXED;
		stepSize = stepSeconds > 0.0 ? stepSeconds : DEFAULT_FIXED_STEP;
		this.maxFixedStepsPerAdvance = maxStepsPerAdvance > 0 ? maxStepsPerAdvance : 1;
		return this;
	}

	public function variable():TimeDomain
	{
		mode = TimeDomainMode.VARIABLE;
		accumulator = 0.0;
		return this;
	}

	public function pause():TimeDomain
	{
		paused = true;
		return this;
	}

	public function resume():TimeDomain
	{
		paused = false;
		return this;
	}

	public function resetClock():TimeDomain
	{
		accumulator = 0.0;
		localTime = 0.0;
		return this;
	}

	public function add(object:IAdvanceable):Void
	{
		juggler.add(object);
	}

	public function remove(object:IAdvanceable):Bool
	{
		return juggler.remove(object);
	}

	public function contains(object:IAdvanceable):Bool
	{
		return juggler.contains(object);
	}

	/** Calls `callback` once, `delay` seconds of this domain's time from now. */
	public function after(delay:Float, callback:Void->Void):DelayedCall
	{
		return juggler.delayCall(callback, delay);
	}

	/** Calls `callback` every `interval` seconds of this domain's time; `repeatCount` `0` for ever. */
	public function every(interval:Float, callback:Void->Void, repeatCount:Int = 0):DelayedCall
	{
		return juggler.repeatCall(callback, interval, repeatCount);
	}

	/** Starts a tween on this domain's clock; see {@link Juggler.tween}. */
	public function tween(target:Tweenable, duration:Float, ease:Ease = Ease.LINEAR):Tween
	{
		return juggler.tween(target, duration, ease);
	}

	/** Stops the task a handle names; see {@link Juggler.stop}. */
	public function stop(handle:MotionHandle):MotionHandle
	{
		return juggler.stop(handle);
	}

	public function sequence():SchedulerSequence
	{
		return new SchedulerSequence(this, true);
	}

	public function parallel(builders:Array<SchedulerSequence->Void>):SchedulerSequence
	{
		return sequence().parallel(builders);
	}

	public function advanceTime(time:Float):Void
	{
		if (paused || time == 0.0) return;

		switch (mode)
		{
			case VARIABLE:
				localTime += time * scale;
				juggler.advanceTime(time);

			case FIXED:
				accumulator += time;
				var executedSteps = 0;
				while (accumulator >= stepSize && executedSteps < maxFixedStepsPerAdvance)
				{
					accumulator -= stepSize;
					localTime += stepSize * scale;
					juggler.advanceTime(stepSize);
					executedSteps++;
				}

				if (executedSteps >= maxFixedStepsPerAdvance && accumulator >= stepSize)
				{
					accumulator %= stepSize;
				}
		}
	}

	public function dispose():Void
	{
		accumulator = 0.0;
		localTime = 0.0;
		paused = true;
		if (!sharedDomain && juggler != null)
		{
			juggler.purge();
		}
	}

	private function get_scale():Float
	{
		return juggler != null ? juggler.timeScale : 1.0;
	}

	private function set_scale(value:Float):Float
	{
		if (juggler != null) juggler.timeScale = value;
		return value;
	}
}
