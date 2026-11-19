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
	private var advancing:Bool = false;
	private var emptied:Bool = false;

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
		// During a pass the place is emptied rather than the list shifted, so no other domain misses its turn
		var index = orderedDomains.indexOf(existing);
		if (advancing)
		{
			orderedDomains[index] = null;
			emptied = true;
		}
		else orderedDomains.splice(index, 1);
		return true;
	}

	public function list():Array<TimeDomain>
	{
		return [for (domain in orderedDomains) if (domain != null) domain];
	}

	public function advanceTime(time:Float):Void
	{
		// A domain registered during this pass is first advanced on the next one; nothing is copied per frame
		var count = orderedDomains.length;
		advancing = true;
		try
		{
			for (index in 0...count)
			{
				var domain = orderedDomains[index];
				if (domain != null) domain.advanceTime(time);
			}
		}
		catch (error:Dynamic)
		{
			advancing = false;
			dropRemoved();
			throw error;
		}
		advancing = false;
		dropRemoved();
	}

	private inline function dropRemoved():Void
	{
		if (!emptied) return;
		emptied = false;
		orderedDomains = [for (domain in orderedDomains) if (domain != null) domain];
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
