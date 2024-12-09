package gx.motion.scheduler;

import haxe.ds.StringMap;
import gx.motion.IAdvanceable;
import gx.motion.Juggler;

/**
 * Registry of scheduler time domains for one runtime.
 */
class TimeDomainRegistry implements IAdvanceable
{
	public var shared(default, null):TimeDomain;

	private var domainMap:StringMap<TimeDomain> = new StringMap();
	private var orderedDomains:Array<TimeDomain> = [];

	public function new(sharedJuggler:Juggler)
	{
		shared = new TimeDomain(new TimeDomainID("shared"), sharedJuggler, true);
		domainMap.set(shared.id, shared);
		orderedDomains.push(shared);
	}

	public function domain(?id:TimeDomainID):TimeDomain
	{
		if (id == null) return shared;

		var key:String = id;
		var existing = domainMap.get(key);
		if (existing != null) return existing;

		var created = new TimeDomain(id, new Juggler(), false);
		domainMap.set(key, created);
		orderedDomains.push(created);
		return created;
	}

	public inline function get(?id:TimeDomainID):TimeDomain
	{
		return domain(id);
	}

	public function exists(id:TimeDomainID):Bool
	{
		if (id == null) return true;
		return domainMap.exists(id);
	}

	public function remove(id:TimeDomainID):Bool
	{
		if (id == null) return false;
		var key:String = id;
		if (key == shared.id) return false;

		var existing = domainMap.get(key);
		if (existing == null) return false;

		existing.dispose();
		domainMap.remove(key);
		orderedDomains.remove(existing);
		return true;
	}

	public function list():Array<TimeDomain>
	{
		return orderedDomains.copy();
	}

	public function advanceTime(time:Float):Void
	{
		// Snapshot the domain list so a callback that registers a new domain during
		// this pass does not get advanced twice this frame; it is first advanced on
		// the next frame instead.
		var snapshot = orderedDomains.copy();
		for (domain in snapshot)
		{
			if (domain != null) domain.advanceTime(time);
		}
	}

	public function dispose():Void
	{
		for (index in 0...orderedDomains.length)
		{
			var domain = orderedDomains[index];
			if (domain != null) domain.dispose();
		}
		domainMap = new StringMap();
		orderedDomains = [];
		shared = null;
	}
}
