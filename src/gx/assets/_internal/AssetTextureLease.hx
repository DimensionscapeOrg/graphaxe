package gx.assets._internal;

import gx.events.TextureStreamEvent;
import gx.runtime.GraphaxeRuntime;
import gx.textures.Texture;
import gx.textures.TextureStream;
import gx.textures.TextureStreamOptions;
import gx.textures.TextureUploadQueue;

/** One stream's use of a typed texture. The asset manager owns the shared backing. */
@:dox(hide)
class AssetTextureLease
{
	private var owner:SharedAssetTexture;
	public var ready:(Texture, String)->Void;
	public var changed:(Texture, String)->Void;
	public var failed:Dynamic->Void;
	public var delivered:Bool = false;
	public var loadPath(get, never):String;
	private function get_loadPath():String return owner != null ? owner.selectedPath() : null;

	public function new(owner:SharedAssetTexture) this.owner = owner;

	public function start():Void
	{
		if (owner != null) owner.loadLease(this);
	}

	public function release():Void
	{
		var record = owner;
		owner = null;
		ready = null;
		changed = null;
		failed = null;
		if (record != null) record.release(this);
	}
}

/** One loading operation and one resident handle for eager and streamed consumers of a typed ref. */
@:dox(hide)
class SharedAssetTexture
{
	public var keepCached:Bool;
	public var managedLoadPending(default, null):Bool = false;
	public var texture(default, null):Texture;
	public final ownerPath:String;
	public var leased(get, never):Bool;
	private function get_leased():Bool return leases.length > 0;
	/** Whether it is being loaded for the manager, or for somebody who asked the manager for it. */
	public var awaited(get, never):Bool;
	private function get_awaited():Bool return managedLoadPending || waiters.length > 0;
	private final manager:AssetManager;
	private final path:String;
	private final queue:TextureUploadQueue;
	private final runtime:GraphaxeRuntime;
	private final managedLoad:(Texture->Void, Dynamic->Void)->Void;
	private final cache:Texture->Void;
	private final unused:SharedAssetTexture->Void;
	private final leases:Array<AssetTextureLease> = [];
	private var waiters:Array<{ready:Texture->Void, failed:Dynamic->Void}> = [];
	private var producer:TextureStream;
	private var resident = false;
	private var started = false;
	private var closed = false;
	private var loadPath = "whole-payload";

	public function new(manager:AssetManager, ownerPath:String, path:String, queue:TextureUploadQueue, runtime:GraphaxeRuntime, keepCached:Bool,
			managedLoad:(Texture->Void, Dynamic->Void)->Void, cache:Texture->Void, unused:SharedAssetTexture->Void)
	{
		this.manager = manager;
		this.ownerPath = ownerPath;
		this.path = path;
		this.queue = queue;
		this.runtime = runtime;
		this.keepCached = keepCached;
		this.managedLoad = managedLoad;
		this.cache = cache;
		this.unused = unused;
	}

	public function selectedPath():String
	{
		var entry = producer != null ? producer.getEntry("asset") : null;
		return entry != null && entry.loadPath != null ? entry.loadPath : loadPath;
	}

	public function acquire():AssetTextureLease
	{
		var lease = new AssetTextureLease(this);
		leases.push(lease);
		return lease;
	}

	public function release(lease:AssetTextureLease):Void
	{
		leases.remove(lease);
		unused(this);
	}

	public function loadLease(lease:AssetTextureLease):Void
	{
		if (resident) deliver(lease);
		else start();
	}

	public function loadCached(ready:Texture->Void, failed:Dynamic->Void):Void
	{
		keepCached = true;
		if (resident)
		{
			if (ready != null) ready(texture);
		}
		else
		{
			waiters.push({ready: ready, failed: failed});
			start();
		}
	}

	/** Lets go of it. Whoever still waits for it is to be told, by what this returns. */
	public function dispose():Array<Dynamic->Void>
	{
		if (closed) return [];
		closed = true;
		stopProducer();
		for (lease in leases.copy()) lease.release();
		var unanswered = [for (waiter in waiters) if (waiter.failed != null) waiter.failed];
		waiters = [];
		return unanswered;
	}

	private function start():Void
	{
		if (started || closed) return;
		started = true;
		if (path == null)
		{
			startManaged();
			return;
		}
		var options = new TextureStreamOptions(0, 0, MANUAL, false);
		options.uploadQueue = queue;
		producer = new TextureStream(manager, options, runtime);
		producer.addEventListener(TextureStreamEvent.CHANGE, onProducerChange);
		producer.addPath("asset", path);
		producer.request("asset");
	}

	private function startManaged():Void
	{
		managedLoadPending = true;
		try
		{
			managedLoad(function(value)
			{
				managedLoadPending = false;
				if (closed) return;
				if (value == null) fail(new gx.errors.AssetError("Typed texture load returned no texture."));
				else publish(value, "whole-payload");
			}, function(error)
			{
				managedLoadPending = false;
				if (!closed) fail(error);
			});
		}
		catch (error:Dynamic)
		{
			// Once it was answered this is the error of somebody it was handed to. Before, it couldn't be asked for
			if (!managedLoadPending) throw error;
			managedLoadPending = false;
			fail(error);
		}
	}

	private function onProducerChange(event:TextureStreamEvent):Void
	{
		switch (event.changeType)
		{
			case RESIDENT_CHANGED:
				publish(event.entry.texture, event.entry.loadPath);
			case EVICTED:
				resident = false;
				for (lease in leases.copy())
					if (lease.delivered && lease.changed != null) lease.changed(texture, loadPath);
			case LOAD_FAILED:
				if (texture == null)
				{
					stopProducer();
					startManaged();
				}
				else fail(event.error);
			default:
		}
	}

	private function publish(value:Texture, path:String):Void
	{
		texture = value;
		loadPath = path;
		resident = true;
		cache(value);
		var pending = waiters;
		waiters = [];
		var tell:Array<Void->Void> = [for (waiter in pending) if (waiter.ready != null) () -> waiter.ready(value)];
		for (lease in leases) tell.push(() -> deliver(lease));
		tell.push(() -> unused(this));
		LoadCallback.tellEach(tell, one -> one());
	}

	private function deliver(lease:AssetTextureLease):Void
	{
		if (lease.delivered)
		{
			if (lease.changed != null) lease.changed(texture, loadPath);
		}
		else if (lease.ready != null)
		{
			lease.delivered = true;
			lease.ready(texture, loadPath);
		}
	}

	private function fail(error:Dynamic):Void
	{
		if (producer == null) started = false;
		var pending = waiters;
		waiters = [];
		var tell:Array<Void->Void> = [for (waiter in pending) if (waiter.failed != null) () -> waiter.failed(error)];
		for (lease in leases) tell.push(() -> if (lease.failed != null) lease.failed(error));
		tell.push(() -> unused(this));
		LoadCallback.tellEach(tell, one -> one());
	}

	private function stopProducer():Void
	{
		if (producer == null) return;
		var previous = producer;
		producer = null;
		previous.removeEventListener(TextureStreamEvent.CHANGE, onProducerChange);
		previous.dispose();
	}
}
