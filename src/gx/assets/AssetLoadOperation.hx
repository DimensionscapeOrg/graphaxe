package gx.assets;

import gx.errors.AssetError;

/**
 * Standalone queue used to batch asset loads through an {@link AssetManager}.
 */
class AssetLoadOperation
{
	/** Number of items completed in the current run. */
	public var completedItemCount(get, never):Int;
	/** Whether the operation is currently processing its queue. */
	public var isActive(get, never):Bool;
	/** Whether the last run was cancelled. */
	public var isCancelled(get, never):Bool;
	/** Completion ratio for the current run. */
	public var progressRatio(get, never):Float;
	/** Number of items still waiting in the queue. */
	public var queuedItemCount(get, never):Int;
	/** Total number of items captured for the current run. */
	public var totalItemCount(get, never):Int;

	private var cancelled:Bool = false;
	private var completed:Int = 0;
	private var generation:Int = 0;
	private var manager:AssetManager;
	private var queue:Array<AssetQueueItem> = [];
	private var queueActive:Bool = false;
	private var total:Int = 0;

	/**
	 * Creates a new load operation bound to an asset manager.
	 *
	 * @param manager Asset manager used to execute queued work.
	 * @throws AssetError If `manager` is `null`.
	 */
	public function new(manager:AssetManager)
	{
		if (manager == null) throw new AssetError("Asset load operation requires an asset manager.");
		this.manager = manager;
	}

	/** Queues a text asset. */
	public function enqueueText(name:String, path:String):Void
	{
		enqueueItem(AssetQueueItem.text(name, path));
	}

	/** Queues a typed asset reference. */
	public function enqueue<T>(ref:AssetRef<T>):Void
	{
		if (!ref.isValid()) return;
		enqueueItem(AssetQueueItem.assetRef(ref.id));
	}

	/** Queues a bytes asset. */
	public function enqueueBytes(name:String, path:String):Void
	{
		enqueueItem(AssetQueueItem.bytes(name, path));
	}

	/** Queues an XML asset. */
	public function enqueueXml(name:String, path:String):Void
	{
		enqueueItem(AssetQueueItem.xml(name, path));
	}

	/** Queues a JSON asset. */
	public function enqueueJson(name:String, path:String):Void
	{
		enqueueItem(AssetQueueItem.json(name, path));
	}

	/** Queues bitmap data. */
	public function enqueueBitmapData(name:String, path:String):Void
	{
		enqueueItem(AssetQueueItem.bitmapData(name, path));
	}

	/** Queues a texture load. */
	public function enqueueTexture(name:String, path:String, ?arrayFamilyName:String, arrayLayer:Int = -1):Void
	{
		enqueueItem(AssetQueueItem.texture(name, path, arrayFamilyName, arrayLayer));
	}

	/** Queues a grid tileset load. */
	public function enqueueGridTileset(name:String, path:String, tileWidth:Int, tileHeight:Int, margin:Int = 0, spacing:Int = 0, ?arrayFamilyName:String,
			arrayLayer:Int = -1):Void
	{
		enqueueItem(AssetQueueItem.gridTileset(name, path, tileWidth, tileHeight, margin, spacing, arrayFamilyName, arrayLayer));
	}

	/** Queues a sound load. */
	public function enqueueSound(name:String, path:String):Void
	{
		enqueueItem(AssetQueueItem.sound(name, path));
	}

	/** Queues a fully loaded `Sound` load. */
	public function enqueueLoadedSound(name:String, path:String):Void
	{
		enqueueItem(AssetQueueItem.loadedSound(name, path));
	}

	/** Queues a texture atlas load. */
	public function enqueueTextureAtlas(name:String, texturePath:String, xmlPath:String, ?arrayFamilyName:String, arrayLayer:Int = -1):Void
	{
		enqueueItem(AssetQueueItem.textureAtlas(name, texturePath, xmlPath, arrayFamilyName, arrayLayer));
	}

	/**
	 * Queues all resident assets required by a bundle.
	 */
	public function enqueueBundle(bundle:AssetBundleRef):Void
	{
		if (!bundle.isValid())
		{
			throw new AssetError("Cannot enqueue an invalid asset bundle ref. " + manager.__describeBundleState(bundle));
		}

		var catalog = manager.catalog;
		if (catalog == null)
		{
			throw new AssetError("Cannot enqueue asset bundle ref#" + bundle.id + " because no asset catalog is attached. " + manager.__describeBundleState(bundle));
		}

		var bundleEntry = catalog.getBundle(bundle);
		if (bundleEntry == null)
		{
			throw new AssetError("Cannot enqueue asset bundle ref#" + bundle.id + " because it does not exist in the active asset catalog. "
				+ manager.__describeBundleState(bundle));
		}

		var uniqueResidents:Array<Int> = [];
		for (entryId in bundleEntry.entryIds)
		{
			var entry = catalog.getEntry(cast entryId);
			if (entry == null) continue;
			var residentId = entry.residentId >= 0 ? entry.residentId : entry.id;
			if (uniqueResidents.indexOf(residentId) == -1) uniqueResidents.push(residentId);
		}

		for (residentId in uniqueResidents)
		{
			enqueueItem(AssetQueueItem.assetRef(residentId));
		}
	}

	/** Cancels the current or pending queue and clears all queued items. */
	public function cancel():Void
	{
		cancelled = queueActive || queue.length > 0;
		generation++;
		queueActive = false;
		queue.resize(0);
		completed = 0;
		total = 0;
	}

	/**
	 * Starts loading the current queue.
	 *
	 * @param onProgress Progress callback receiving completed count, total count, and ratio.
	 * @param onComplete Optional completion callback.
	 * @param onError Optional error callback.
	 * @param maxConcurrentLoads Maximum number of queue items to process at once. Values below `1`
	 * clamp to `1`.
	 * @throws AssetError If the operation is already active.
	 */
	public function load(?onProgress:Int->Int->Float->Void, ?onComplete:Void->Void, ?onError:Dynamic->Void, maxConcurrentLoads:Int = 1):Void
	{
		if (queueActive) throw new AssetError("Asset load operation is already active.");

		cancelled = false;
		total = queue.length;
		completed = 0;
		var resolvedConcurrency = maxConcurrentLoads > 0 ? maxConcurrentLoads : 1;
		var inFlight = 0;
		var finishing = false;
		// Set while an error leaves `fail`, so the catches around it let it through
		var escaping = false;

		var fail = function(error:Dynamic):Void
		{
			if (finishing) return;
			finishing = true;
			queueActive = false;
			queue.resize(0);
			escaping = true;
			if (onError != null) onError(error);
			else throw error;
			escaping = false;
		};
		var report = function():Void
		{
			if (onProgress != null) onProgress(completed, total, total > 0 ? completed / total : 1.0);
		};
		var complete = function():Void
		{
			if (onComplete != null) onComplete();
		};

		if (total == 0)
		{
			try
			{
				report();
				complete();
			}
			catch (error:Dynamic)
			{
				fail(createCallbackError("completion", error, null));
			}
			return;
		}

		queueActive = true;
		var activeGeneration = ++generation;
		var drainingQueue = false;

		var finalizeIfDone:Void->Void = null;
		finalizeIfDone = function()
		{
			if (!queueActive || activeGeneration != generation || finishing) return;
			if (queue.length == 0 && inFlight == 0)
			{
				finishing = true;
				queueActive = false;
				try
				{
					report();
					complete();
				}
				catch (error:Dynamic)
				{
					// The queue had already finished, and `fail` ignores errors after that
					finishing = false;
					fail(createCallbackError("completion", error, null));
				}
			}
		};

		var processNext:Void->Void = null;
		processNext = function()
		{
			if (!queueActive || activeGeneration != generation || finishing) return;
			if (drainingQueue) return;
			drainingQueue = true;
			var pendingError:Dynamic = null;
			try
			{
				while (inFlight < resolvedConcurrency && queue.length > 0)
				{
					var item = queue.shift();
					inFlight++;
					executeQueueItem(item, function()
					{
						if (!queueActive || activeGeneration != generation || finishing) return;
						try
						{
							inFlight--;
							completed++;
							report();
							finalizeIfDone();
						}
						catch (error:Dynamic)
						{
							if (escaping) throw error;
							fail(createCallbackError("progress", error, item));
							return;
						}
						processNext();
					}, function(error:Dynamic)
					{
						// The load tells what its callback threw here
						if (escaping) throw error;
						if (!queueActive || activeGeneration != generation || finishing) return;
						inFlight--;
						fail(error);
					});
				}
				finalizeIfDone();
			}
			catch (error:Dynamic)
			{
				drainingQueue = false;
				if (escaping) throw error;
				pendingError = error;
			}

			drainingQueue = false;
			if (pendingError != null)
			{
				fail(createCallbackError("startup", pendingError, null));
				return;
			}

			if (queueActive && activeGeneration == generation && !finishing && inFlight < resolvedConcurrency && queue.length > 0)
			{
				processNext();
			}
		};

		try
		{
			report();
			processNext();
		}
		catch (error:Dynamic)
		{
			if (escaping) throw error;
			fail(createCallbackError("startup", error, null));
		}
	}

	private function createCallbackError(phase:String, error:Dynamic, item:AssetQueueItem):AssetError
	{
		var parts:Array<String> = [];
		parts.push("Asset load operation " + phase + " callback failed.");
		parts.push("progress=" + completed + "/" + total + ".");
		parts.push("queued=" + queue.length + ".");
		if (item != null)
		{
			parts.push("activeItem=" + describeQueueItem(item) + ".");
		}
		return new AssetError(parts.join(" "), error);
	}

	private function describeQueueItem(item:AssetQueueItem):String
	{
		if (item == null) return "unknown";
		return switch (item.kind)
		{
			case TEXT, BYTES, XML, JSON, BITMAP_DATA, TEXTURE, GRID_TILESET, SOUND, LOADED_SOUND:
				item.path != null && item.path.length > 0 ? item.kind + "(" + item.path + ")" : Std.string(item.kind);
			case TEXTURE_ATLAS:
				"TEXTURE_ATLAS(" + item.texturePath + ", " + item.xmlPath + ")";
			case ASSET_REF:
				"ASSET_REF#" + item.assetId;
		}
	}

	private function enqueueItem(item:AssetQueueItem):Void
	{
		if (queueActive) throw new AssetError("Cannot enqueue assets while the load operation is active.");
		cancelled = false;
		queue.push(item);
		completed = 0;
		total = queue.length;
	}

	private function executeQueueItem(item:AssetQueueItem, onComplete:Void->Void, onError:Dynamic->Void):Void
	{
		switch (item.kind)
		{
			case TEXT:
				manager.loadText(item.name, item.path, function(_) onComplete(), onError);
			case BYTES:
				manager.loadBytes(item.name, item.path, function(_) onComplete(), onError);
			case XML:
				manager.loadXml(item.name, item.path, function(_) onComplete(), onError);
			case JSON:
				manager.loadJson(item.name, item.path, function(_) onComplete(), onError);
			case BITMAP_DATA:
				manager.loadBitmapData(item.name, item.path, function(_) onComplete(), onError);
			case TEXTURE:
				manager.loadTexture(item.name, item.path, function(_) onComplete(), onError, item.arrayFamilyName, item.arrayLayer);
			case GRID_TILESET:
				manager.loadGridTileset(item.name, item.path, item.tileWidth, item.tileHeight, function(_) onComplete(), onError, item.margin, item.spacing,
					item.arrayFamilyName, item.arrayLayer);
			case SOUND:
				manager.loadSound(item.name, item.path, function(_) onComplete(), onError);
			case LOADED_SOUND:
				manager.loadLoadedSound(item.name, item.path, function(_) onComplete(), onError);
			case TEXTURE_ATLAS:
				manager.loadTextureAtlas(item.name, item.texturePath, item.xmlPath, function(_) onComplete(), onError, item.arrayFamilyName, item.arrayLayer);
			case ASSET_REF:
				manager.load(cast item.assetId, function(_) onComplete(), onError);
		}
	}

	private inline function get_completedItemCount():Int
	{
		return completed;
	}

	private inline function get_isActive():Bool
	{
		return queueActive;
	}

	private inline function get_isCancelled():Bool
	{
		return cancelled;
	}

	private inline function get_progressRatio():Float
	{
		return total > 0 ? completed / total : 1.0;
	}

	private inline function get_queuedItemCount():Int
	{
		return queue.length;
	}

	private inline function get_totalItemCount():Int
	{
		return total;
	}
}

private enum AssetQueueItemKind
{
	TEXT;
	BYTES;
	XML;
	JSON;
	BITMAP_DATA;
	TEXTURE;
	GRID_TILESET;
	SOUND;
	LOADED_SOUND;
	TEXTURE_ATLAS;
	ASSET_REF;
}

private class AssetQueueItem
{
	public var arrayFamilyName:String;
	public var arrayLayer:Int = -1;
	public var assetId:Int = -1;
	public var kind:AssetQueueItemKind;
	public var margin:Int = 0;
	public var name:String;
	public var path:String;
	public var spacing:Int = 0;
	public var texturePath:String;
	public var tileHeight:Int = 0;
	public var tileWidth:Int = 0;
	public var xmlPath:String;

	public function new(kind:AssetQueueItemKind, name:String, path:String = null)
	{
		this.kind = kind;
		this.name = name;
		this.path = path;
	}

	public static function text(name:String, path:String):AssetQueueItem
	{
		return new AssetQueueItem(TEXT, name, path);
	}

	public static function bytes(name:String, path:String):AssetQueueItem
	{
		return new AssetQueueItem(BYTES, name, path);
	}

	public static function xml(name:String, path:String):AssetQueueItem
	{
		return new AssetQueueItem(XML, name, path);
	}

	public static function json(name:String, path:String):AssetQueueItem
	{
		return new AssetQueueItem(JSON, name, path);
	}

	public static function bitmapData(name:String, path:String):AssetQueueItem
	{
		return new AssetQueueItem(BITMAP_DATA, name, path);
	}

	public static function texture(name:String, path:String, ?arrayFamilyName:String, arrayLayer:Int = -1):AssetQueueItem
	{
		var item = new AssetQueueItem(TEXTURE, name, path);
		item.arrayFamilyName = arrayFamilyName;
		item.arrayLayer = arrayLayer;
		return item;
	}

	public static function gridTileset(name:String, path:String, tileWidth:Int, tileHeight:Int, margin:Int = 0, spacing:Int = 0, ?arrayFamilyName:String,
			arrayLayer:Int = -1):AssetQueueItem
	{
		var item = new AssetQueueItem(GRID_TILESET, name, path);
		item.tileWidth = tileWidth;
		item.tileHeight = tileHeight;
		item.margin = margin;
		item.spacing = spacing;
		item.arrayFamilyName = arrayFamilyName;
		item.arrayLayer = arrayLayer;
		return item;
	}

	public static function sound(name:String, path:String):AssetQueueItem
	{
		return new AssetQueueItem(SOUND, name, path);
	}

	public static function loadedSound(name:String, path:String):AssetQueueItem
	{
		return new AssetQueueItem(LOADED_SOUND, name, path);
	}

	public static function textureAtlas(name:String, texturePath:String, xmlPath:String, ?arrayFamilyName:String, arrayLayer:Int = -1):AssetQueueItem
	{
		var item = new AssetQueueItem(TEXTURE_ATLAS, name);
		item.texturePath = texturePath;
		item.xmlPath = xmlPath;
		item.arrayFamilyName = arrayFamilyName;
		item.arrayLayer = arrayLayer;
		return item;
	}

	public static function assetRef(assetId:Int):AssetQueueItem
	{
		var item = new AssetQueueItem(ASSET_REF, "");
		item.assetId = assetId;
		return item;
	}
}
