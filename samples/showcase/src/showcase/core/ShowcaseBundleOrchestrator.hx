package showcase.core;

import gx.assets.AssetBundleRef;
import gx.runtime.GraphaxeRuntime;

class ShowcaseBundleOrchestrator
{
	public var prepareConcurrency(get, set):Int;

	private var pinned:Map<Int, Bool> = [];
	private var preparing:Map<Int, Bool> = [];
	private var prepareConcurrencyValue:Int;
	private var runtime:GraphaxeRuntime;

	public function new(runtime:GraphaxeRuntime)
	{
		this.runtime = runtime;
		prepareConcurrency = #if (js && html5) 6 #else 1 #end;
	}

	public function prepare(bundle:AssetBundleRef, onProgress:(Int, Int, Float) -> Void, onComplete:Void->Void, onError:String->Void):Void
	{
		if (!bundle.isValid())
		{
			if (onError != null) onError("Invalid bundle reference.");
			return;
		}

		var key = bundle.id;
		if (pinned.exists(key))
		{
			if (onProgress != null) onProgress(1, 1, 1.0);
			if (onComplete != null) onComplete();
			return;
		}
		if (preparing.exists(key))
		{
			return;
		}

		preparing.set(key, true);
		runtime.assets.prepare(bundle, function(done, total, ratio)
		{
			if (onProgress != null) onProgress(done, total, ratio);
		}, function()
		{
			preparing.remove(key);
			runtime.assets.pin(bundle);
			pinned.set(key, true);
			if (onComplete != null) onComplete();
		}, function(error)
		{
			preparing.remove(key);
			if (onError != null) onError(Std.string(error));
		}, prepareConcurrency);
	}

	public function isPinned(bundle:AssetBundleRef):Bool
	{
		return bundle.isValid() && pinned.exists(bundle.id);
	}

	public function release(bundle:AssetBundleRef, forceEvict:Bool = false):Void
	{
		if (!bundle.isValid()) return;
		runtime.assets.release(bundle);
		pinned.remove(bundle.id);
		if (forceEvict)
		{
			forceEvictBundle(bundle);
		}
	}

	public function releaseAll(bundles:Array<AssetBundleRef>, keepIds:Map<Int, Bool>, forceEvict:Bool = false):Void
	{
		if (bundles == null) return;
		for (bundle in bundles)
		{
			if (!bundle.isValid()) continue;
			if (keepIds != null && keepIds.exists(bundle.id)) continue;
			release(bundle, forceEvict);
		}
	}

	private function forceEvictBundle(bundle:AssetBundleRef):Void
	{
		@:privateAccess var bundleEntry = runtime.assets.requireBundle(bundle);
		@:privateAccess var catalog = runtime.assets.catalogValue;
		if (bundleEntry == null || catalog == null || bundleEntry.entryIds == null) return;

		var residentIds:Map<Int, Bool> = [];
		for (entryId in bundleEntry.entryIds)
		{
			var entry = catalog.getEntry(cast entryId);
			if (entry == null) continue;
			var residentId = entry.residentId >= 0 ? entry.residentId : entry.id;
			if (residentIds.exists(residentId)) continue;
			residentIds.set(residentId, true);
			var resident = catalog.getEntry(cast residentId);
			if (resident != null)
			{
				@:privateAccess runtime.assets.evictResident(resident);
			}
		}
	}

	private function set_prepareConcurrency(value:Int):Int
	{
		prepareConcurrencyValue = value > 0 ? value : 1;
		return prepareConcurrencyValue;
	}

	private function get_prepareConcurrency():Int
	{
		return prepareConcurrencyValue;
	}
}
