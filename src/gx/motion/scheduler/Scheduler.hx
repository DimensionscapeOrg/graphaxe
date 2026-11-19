package gx.motion.scheduler;

import gx.motion.DelayedCall;
import gx.motion.IAdvanceable;
import gx.motion.Juggler;
import gx.motion.tween.Ease;
import gx.motion.tween.Tween;
import gx.motion.tween.Tweenable;

/**
 * Higher-order scheduling layer that organizes motion work into named time domains.
 */
class Scheduler implements IAdvanceable
{
	public var domains(default, null):TimeDomainRegistry;

	public function new(sharedJuggler:Juggler)
	{
		domains = new TimeDomainRegistry(sharedJuggler);
	}

	public var shared(get, never):TimeDomain;

	public inline function domain(?id:TimeDomainID):TimeDomain
	{
		return domains.domain(id);
	}

	public function after(delay:Float, callback:Void->Void, ?domainID:TimeDomainID):DelayedCall
	{
		return domain(domainID).after(delay, callback);
	}

	public function every(interval:Float, callback:Void->Void, repeatCount:Int = 0, ?domainID:TimeDomainID):DelayedCall
	{
		return domain(domainID).every(interval, callback, repeatCount);
	}

	public function tween(target:Tweenable, duration:Float, ease:Ease = Ease.LINEAR, ?domainID:TimeDomainID):Tween
	{
		return domain(domainID).tween(target, duration, ease);
	}

	public function sequence(?domainID:TimeDomainID):SchedulerSequence
	{
		return domain(domainID).sequence();
	}

	public function parallel(builders:Array<SchedulerSequence->Void>, ?domainID:TimeDomainID):SchedulerSequence
	{
		return domain(domainID).parallel(builders);
	}

	public function advanceTime(time:Float):Void
	{
		domains.advanceTime(time);
	}

	public function dispose():Void
	{
		if (domains != null) domains.dispose();
	}

	private inline function get_shared():TimeDomain
	{
		return domains.shared;
	}
}
