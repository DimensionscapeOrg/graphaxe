package gx.motion.scheduler;

import gx.motion.DelayedCall;
import gx.motion.IAdvanceable;
import gx.motion.Juggler;
import gx.motion.tween.Tween;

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

	public function after(delay:Float, callback:Dynamic, ?args:Array<Dynamic>, ?domainID:TimeDomainID):DelayedCall
	{
		return domain(domainID).after(delay, callback, args);
	}

	public function every(interval:Float, callback:Dynamic, repeatCount:Int = 0, ?args:Array<Dynamic>, ?domainID:TimeDomainID):DelayedCall
	{
		return domain(domainID).every(interval, callback, repeatCount, args);
	}

	public function animate(target:Dynamic, duration:Float, ?transition:Dynamic, ?domainID:TimeDomainID):Tween
	{
		return domain(domainID).animate(target, duration, transition);
	}

	public function tween(target:Dynamic, duration:Float, properties:Dynamic, ?transition:Dynamic, ?domainID:TimeDomainID):Tween
	{
		return domain(domainID).tween(target, duration, properties, transition);
	}

	public function to(target:Dynamic, duration:Float, properties:Dynamic, ?transition:Dynamic, ?domainID:TimeDomainID):Tween
	{
		return domain(domainID).to(target, duration, properties, transition);
	}

	public function from(target:Dynamic, duration:Float, properties:Dynamic, ?transition:Dynamic, ?domainID:TimeDomainID):Tween
	{
		return domain(domainID).from(target, duration, properties, transition);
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
