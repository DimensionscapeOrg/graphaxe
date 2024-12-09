package gx.motion.scheduler;

import gx.motion.DelayedCall;
import gx.motion.IAdvanceable;
import gx.motion.Juggler;
import gx.motion.tween.Tween;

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

	public function add(object:IAdvanceable):Int
	{
		return juggler.add(object);
	}

	public function remove(object:IAdvanceable):Int
	{
		return juggler.remove(object);
	}

	public function contains(object:IAdvanceable):Bool
	{
		return juggler.contains(object);
	}

	public function after(delay:Float, callback:Dynamic, ?args:Array<Dynamic>):DelayedCall
	{
		return juggler.delayCall(callback, delay, args);
	}

	public function every(interval:Float, callback:Dynamic, repeatCount:Int = 0, ?args:Array<Dynamic>):DelayedCall
	{
		return juggler.repeatCall(callback, interval, repeatCount, args);
	}

	public function animate(target:Dynamic, duration:Float, ?transition:Dynamic):Tween
	{
		return juggler.animate(target, duration, transition);
	}

	public function tween(target:Dynamic, duration:Float, properties:Dynamic, ?transition:Dynamic):Tween
	{
		return juggler.tween(target, duration, properties, transition);
	}

	public function to(target:Dynamic, duration:Float, properties:Dynamic, ?transition:Dynamic):Tween
	{
		return juggler.to(target, duration, properties, transition);
	}

	public function from(target:Dynamic, duration:Float, properties:Dynamic, ?transition:Dynamic):Tween
	{
		return juggler.from(target, duration, properties, transition);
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
