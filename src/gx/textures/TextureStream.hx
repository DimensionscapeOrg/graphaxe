package gx.textures;

import gx.assets._internal.AssetTextureLease;
import gx.assets._internal.LoadCallback;
import haxe.io.Bytes;
import haxe.io.Path;
import gx.assets.AssetManager;
import gx.assets.AssetRef;
import gx.display.BitmapData;
import gx.errors.ArgumentError;
import gx.errors.StateError;
import gx.events.Event;
import gx.events.EventDispatcher;
import gx.events.TextureStreamEvent;
import gx.math.Rectangle;
import gx.runtime.GraphaxeRuntime;
import gx.textures.TextureUploadQueue.TextureUploadTicket;

/**
 * Real texture-residency manager for whole textures and multi-level texture variants.
 *
 * `TextureStream` keeps one stable published `Texture` handle per logical id. Higher-level code can
 * register one or more source levels for an entry, then `request()`, `prefetch()`, `release()`,
 * and `evict()` resident levels over time. The stream can enforce resident-entry and resident-byte
 * budgets automatically, making it the framework's real texture-streaming surface instead of an
 * atlas-packing wrapper.
 *
 * For atlas paging and batching compatibility domains, use {@link TextureTree}. `TextureStream`
 * manages residency for full textures; `TextureTree` manages batching and atlas pages.
 */
class TextureStream extends EventDispatcher
{
	private static var nextTempLoadId:Int = 0;

	private var assetManager:AssetManager;
	private var disposed:Bool = false;
	private var entryIds:Array<String>;
	private var entries:Map<String, TextureStreamEntry>;
	private var entryIndexById:Map<String, Int>;
	private var placeholderTexture:Texture;
	private var runtime:GraphaxeRuntime;
	private var sourcesById:Map<String, Map<Int, TextureStreamSource>>;
	private var touchTickSeed:Int = 0;
	private var tokenSeed:Int = 0;

	/** Number of entries currently loading a source level. */
	public var loadingCount(default, null):Int = 0;
	/** Construction options cloned into this stream at creation time. */
	public var options(default, null):TextureStreamOptions;
	/** Estimated resident bytes currently tracked by the stream. */
	public var residentBytes(default, null):Float = 0.0;
	/** Number of entries that currently have a resident level. */
	public var residentCount(default, null):Int = 0;
	/** Number of logical entries currently registered with the stream. */
	public var textureCount(get, never):Int;

	public function new(?assetManager:AssetManager, ?options:TextureStreamOptions, ?runtime:GraphaxeRuntime)
	{
		super();
		this.assetManager = assetManager;
		var defaults = options != null ? options : (runtime != null ? runtime.textureStreamDefaults : null);
		this.options = defaults != null ? defaults.clone() : new TextureStreamOptions();
		this.runtime = runtime;
		this.entries = new Map();
		this.entryIds = [];
		this.entryIndexById = new Map();
		this.sourcesById = new Map();
		this.placeholderTexture = Texture.empty(1, 1, true, false,
			this.options != null && this.options.defaultTextureOptions != null ? this.options.defaultTextureOptions.scale : 1.0);
	}

	/**
	 * Registers CPU bitmap data as a streamable source level.
	 *
	 * The bitmap is snapshotted into immutable source bytes immediately, so the caller remains free
	 * to dispose the original `BitmapData` after registration.
	 *
	 * @return The stable published texture handle for the entry.
	 */
	public function addBitmapData(id:String, bitmapData:BitmapData, level:Int = 0):Texture
	{
		ensureActive();
		if (bitmapData == null) throw new ArgumentError("TextureStream.addBitmapData requires BitmapData.");
		registerSource(id, createSnapshotSourceFromBitmapData(level, bitmapData));
		return entries.get(id).texture;
	}

	/**
	 * Registers an asset-ref-backed source level.
	 *
	 * A lease shares the AssetManager's backing with other typed loads. With an upload queue,
	 * a cold cooked RGBA8 asset can be uploaded in bounded strips.
	 *
	 * @return The stable published texture handle for the entry.
	 */
	public function addAssetRef(id:String, ref:AssetRef<Texture>, level:Int = 0, ?logicalWidth:Float, ?logicalHeight:Float, estimatedBytes:Float = -1.0):Texture
	{
		ensureActive();
		if (assetManager == null) throw new StateError("TextureStream.addAssetRef requires an AssetManager.");
		if (!ref.isValid()) throw new ArgumentError("TextureStream.addAssetRef requires a valid AssetRef<Texture>.");
		registerSource(id, createAssetRefSource(id, level, ref, logicalWidth, logicalHeight, estimatedBytes));
		return entries.get(id).texture;
	}

	/**
	 * Registers a file-backed source level.
	 *
	 * Raw image paths load through `BitmapData` and `TextureOptions`; compressed `.dds` and `.ktx`
	 * paths load through `Bytes` and `Texture.fromCompressedBytes(...)`.
	 *
	 * @return The stable published texture handle for the entry.
	 */
	public function addPath(id:String, path:String, level:Int = 0, ?logicalWidth:Float, ?logicalHeight:Float, ?textureOptions:TextureOptions, estimatedBytes:Float = -1.0):Texture
	{
		ensureActive();
		if (path == null || path.length == 0) throw new ArgumentError("TextureStream.addPath requires a non-empty path.");
		registerSource(id, createPathSource(id, level, path, logicalWidth, logicalHeight, textureOptions, estimatedBytes));
		return entries.get(id).texture;
	}

	/**
	 * Registers one indexed KTX2 mip as a source resolution. Register the desired levels before
	 * requesting the entry. Only that level's payload is read; native file sources need no whole
	 * encoded-file buffer. With a runtime/shared upload queue, supported raw RGBA8 sources use
	 * bounded pixel/block-row uploads; other paths retain/upload the selected payload whole.
	 * Completed compressed bounded loads expose a producer-owned row reload recipe for staged arrays.
	 */
	public function addKtx2Level(id:String, path:String, mipLevel:Int, ?logicalWidth:Float, ?logicalHeight:Float, ?textureOptions:TextureOptions):Texture
	{
		ensureActive();
		if (path == null || Path.extension(path).toLowerCase() != "ktx2") throw new ArgumentError("Expected a KTX2 path.");
		validateLevel(mipLevel);
		var source = createPathSource(id, mipLevel, path, logicalWidth, logicalHeight, textureOptions, 0);
		source.containerLevel = mipLevel;
		registerSource(id, source);
		return entries.get(id).texture;
	}

	/**
	 * Registers an already-loaded texture as a streamable source level.
	 *
	 * The texture is snapshotted into immutable source bytes immediately. This keeps the source
	 * reloadable and lets the stream reclaim the resident GPU texture later.
	 *
	 * Compressed textures should be registered by path or asset ref instead so they can be reloaded
	 * faithfully.
	 *
	 * @return The stable published texture handle for the entry.
	 */
	public function addTexture(id:String, texture:Texture, level:Int = 0):Texture
	{
		ensureActive();
		if (texture == null) throw new ArgumentError("TextureStream.addTexture requires a Texture.");
		registerSource(id, createSnapshotSourceFromTexture(level, texture));
		return entries.get(id).texture;
	}

	/** Removes every entry and resident texture from the stream. */
	public function clear():Void
	{
		ensureActive();
		var ids = entryIds.copy();
		for (id in ids)
		{
			removeInternal(id, false);
		}
		dispatchChange(TextureResourceChangeType.CLEARED);
	}

	/** Disposes every stream resource and detaches all entries. */
	public function dispose():Void
	{
		if (disposed) return;
		clear();
		if (placeholderTexture != null)
		{
			placeholderTexture.dispose();
			placeholderTexture = null;
		}
		entries = null;
		entryIds = null;
		entryIndexById = null;
		sourcesById = null;
		assetManager = null;
		runtime = null;
		disposed = true;
	}

	/**
	 * Evicts resident entries until the configured budgets are satisfied.
	 *
	 * This is called automatically in `AUTOMATIC` mode and is also available explicitly in
	 * `MANUAL` mode.
	 */
	public function enforceBudget():Void
	{
		ensureActive();
		if (!exceedsBudget()) return;

		var skipped = new Map<String, Bool>();
		while (exceedsBudget())
		{
			var candidate = findEvictionCandidate(skipped);
			if (candidate == null) break;
			skipped.set(candidate.id, true);
			if (!evict(candidate.id))
			{
				continue;
			}
			skipped = new Map();
		}
	}

	/** Evicts the resident level for an entry when it has no active requests. */
	public function evict(id:String):Bool
	{
		ensureActive();
		var entry = entries.get(id);
		if (entry == null) return false;
		if (entry.requestCount > 0) return false;
		var cancelled = cancelPendingUpload(entry);
		if (cancelled) entry.prefetchLevel = -1;
		return releaseResident(entry, true, TextureResourceChangeType.EVICTED) || cancelled;
	}

	/** Returns the entry registered under `id`, or `null` when unknown. */
	public function getEntry(id:String):TextureStreamEntry
	{
		ensureActive();
		return id != null ? entries.get(id) : null;
	}

	/** Returns the entry at a dense zero-based index, or `null` when out of range. */
	public function getEntryAt(index:Int):TextureStreamEntry
	{
		ensureActive();
		return getEntry(getEntryIdAt(index));
	}

	/** Returns the stable entry id at a dense zero-based index, or `null` when out of range. */
	public function getEntryIdAt(index:Int):String
	{
		ensureActive();
		return index >= 0 && index < entryIds.length ? entryIds[index] : null;
	}

	/** Returns a copy of all registered entry ids in dense index order. */
	public function getEntryIds():Array<String>
	{
		ensureActive();
		return entryIds.copy();
	}

	/** Returns the dense zero-based index for an entry id, or `-1` when unknown. */
	public function getEntryIndex(id:String):Int
	{
		ensureActive();
		return id != null && entryIndexById.exists(id) ? entryIndexById.get(id) : -1;
	}

	/** Returns the registered source levels for an entry in ascending detail order. */
	public function getLevels(id:String):Array<Int>
	{
		ensureActive();
		var entry = entries.get(id);
		return entry != null ? entry.getLevels() : [];
	}

	/** Returns the stable published texture handle for an entry, or `null` when unknown. */
	public function getTexture(id:String):Texture
	{
		ensureActive();
		var entry = entries.get(id);
		return entry != null ? entry.texture : null;
	}

	/** @return `true` when an entry with the given id is registered. */
	public function hasTexture(id:String):Bool
	{
		ensureActive();
		return id != null && entries.exists(id);
	}

	/**
	 * Backwards-compatible helper that registers a path-backed level and requests it immediately.
	 *
	 * When the finest registered level becomes resident, `onComplete` receives the stable published
	 * texture handle. Each call is a `request` of its own, to be given back with `release`, whether or not
	 * the texture was there already.
	 */
	public function loadTexture(id:String, path:String, onComplete:Texture->Void, ?onError:Dynamic->Void):Void
	{
		ensureActive();
		if (!hasTexture(id))
		{
			addPath(id, path);
		}
		var entry = entries.get(id);
		if (entry == null) return;
		var complete = LoadCallback.guard(onComplete, onError);
		var targetLevel = resolveRequestedLevel(entry, -1);
		if (entry.resident && entry.residentLevel == targetLevel && !entry.loading)
		{
			request(id);
			complete(entry.texture);
			return;
		}

		var completed = false;
		var listener:TextureStreamEvent->Void = null;
		listener = function(event:TextureStreamEvent)
		{
			if (event == null || event.entryId != id) return;

			switch (event.changeType)
			{
				case RESIDENT_CHANGED:
					var current = entries.get(id);
					if (completed || current == null || !current.resident || current.residentLevel != targetLevel) return;
					completed = true;
					removeEventListener(TextureStreamEvent.CHANGE, listener);
					complete(current.texture);

				case LOAD_FAILED:
					if (completed) return;
					completed = true;
					removeEventListener(TextureStreamEvent.CHANGE, listener);
					(onError != null ? onError : function(_:Dynamic) {})(event.error);

				default:
			}
		};

		addEventListener(TextureStreamEvent.CHANGE, listener);
		request(id);
	}

	/**
	 * Starts an opportunistic load toward a target level without increasing the hard request count.
	 *
	 * Prefetch demand clears automatically once the requested resident level has been reached.
	 *
	 * @return The stable published texture handle for the entry.
	 */
	public function prefetch(id:String, level:Int = -1):Texture
	{
		ensureActive();
		var entry = requireEntry(id, "prefetch");
		var resolvedLevel = resolveRequestedLevel(entry, level);
		if (entry.prefetchLevel < 0 || resolvedLevel < entry.prefetchLevel)
		{
			entry.prefetchLevel = resolvedLevel;
			dispatchChange(TextureResourceChangeType.REQUEST_UPDATED, entry);
		}
		touchEntry(entry);
		ensureEntryTarget(entry);
		return entry.texture;
	}

	/**
	 * Requests an entry and returns its stable published texture handle immediately.
	 *
	 * If the requested level is not already resident, the stream begins loading toward it. Level `0`
	 * is the highest detail. Passing `-1` requests the highest-detail level currently registered for
	 * the entry.
	 */
	public function request(id:String, level:Int = -1):Texture
	{
		ensureActive();
		var entry = requireEntry(id, "request");
		var resolvedLevel = resolveRequestedLevel(entry, level);
		entry.requestCount++;
		if (entry.requestedLevel < 0 || resolvedLevel < entry.requestedLevel)
		{
			entry.requestedLevel = resolvedLevel;
		}
		touchEntry(entry);
		dispatchChange(TextureResourceChangeType.REQUEST_UPDATED, entry);
		ensureEntryTarget(entry);
		return entry.texture;
	}

	/**
	 * Releases one active request for an entry.
	 *
	 * @return Remaining request count after the release.
	 */
	public function release(id:String):Int
	{
		ensureActive();
		var entry = entries.get(id);
		if (entry == null || entry.requestCount <= 0) return 0;

		entry.requestCount--;
		if (entry.requestCount <= 0)
		{
			entry.requestCount = 0;
			entry.requestedLevel = -1;
			if (entry.prefetchLevel < 0) cancelPendingUpload(entry);
		}
		dispatchChange(TextureResourceChangeType.REQUEST_UPDATED, entry);
		if (options.mode == TextureStreamMode.AUTOMATIC) enforceBudget();
		return entry.requestCount;
	}

	/** Removes a registered entry and all of its source levels. */
	public function remove(id:String):Void
	{
		ensureActive();
		removeInternal(id, true);
	}

	private function get_textureCount():Int
	{
		return entryIds.length;
	}

	private function addSourceLevel(entry:TextureStreamEntry, source:TextureStreamSource):Void
	{
		var sourceMap = sourcesById.get(entry.id);
		if (sourceMap == null)
		{
			sourceMap = new Map();
			sourcesById.set(entry.id, sourceMap);
		}
		if (sourceMap.exists(source.level))
		{
			throw new ArgumentError("TextureStream entry `" + entry.id + "` already contains level " + source.level + ".");
		}
		sourceMap.set(source.level, source);
		insertLevel(entry.sourceLevels, source.level);
		applyLogicalSize(entry, source.logicalWidth, source.logicalHeight);
	}

	private function applyLoadedResident(entry:TextureStreamEntry, sourceLevel:Int, loaded:TextureStreamLoadedTexture):Void
	{
		var previousResidentLevel = entry.residentLevel;
		if (entry.resident)
		{
			releaseResident(entry, false, null);
		}

		entry.residentOwner = loaded.owner;
		entry.residentUpload = loaded.upload;
		entry.residentLease = loaded.lease;
		entry.resident = true;
		entry.residentLevel = sourceLevel;
		entry.residentBytes = loaded.bytes;
		entry.lastError = null;
		residentCount++;
		residentBytes += loaded.bytes;
		touchEntry(entry);
		rebindTexture(entry.texture, loaded.texture);
		entry.revision++;
		dispatchChange(TextureResourceChangeType.RESIDENT_CHANGED, entry, previousResidentLevel);
	}

	private function applyLogicalSize(entry:TextureStreamEntry, logicalWidth:Float, logicalHeight:Float):Void
	{
		if (logicalWidth > 0.0)
		{
			if (entry.logicalWidth > 0.0 && Math.abs(entry.logicalWidth - logicalWidth) > 0.0001)
			{
				throw new ArgumentError("TextureStream entry `" + entry.id + "` mixes incompatible logical widths.");
			}
			entry.logicalWidth = logicalWidth;
		}

		if (logicalHeight > 0.0)
		{
			if (entry.logicalHeight > 0.0 && Math.abs(entry.logicalHeight - logicalHeight) > 0.0001)
			{
				throw new ArgumentError("TextureStream entry `" + entry.id + "` mixes incompatible logical heights.");
			}
			entry.logicalHeight = logicalHeight;
		}
	}

	private function buildTempLoadName(id:String, level:Int):String
	{
		var safeId = id != null && id.length > 0 ? id : "texture";
		return "__textureStream/" + safeId + "/level/" + level + "/" + (nextTempLoadId++);
	}

	private function clearPendingPrefetchIfSatisfied(entry:TextureStreamEntry):Void
	{
		if (entry.prefetchLevel >= 0 && entry.resident && entry.residentLevel <= entry.prefetchLevel)
		{
			entry.prefetchLevel = -1;
			dispatchChange(TextureResourceChangeType.REQUEST_UPDATED, entry);
		}
	}

	private function createAssetRefSource(id:String, level:Int, ref:AssetRef<Texture>, logicalWidth:Null<Float>, logicalHeight:Null<Float>, estimatedBytes:Float):TextureStreamSource
	{
		var source = new TextureStreamSource(level, TextureStreamSourceKind.ASSET_REF);
		source.ref = ref;
		source.logicalWidth = logicalWidth != null ? logicalWidth : 0.0;
		source.logicalHeight = logicalHeight != null ? logicalHeight : 0.0;
		source.estimatedBytes = estimatedBytes >= 0 ? estimatedBytes : estimateSourceBytesFromLogicalSize(source.logicalWidth, source.logicalHeight, null);
		source.debugId = id;
		return source;
	}

	private function createEntry(id:String, logicalWidth:Float = 0.0, logicalHeight:Float = 0.0):TextureStreamEntry
	{
		var published = Texture.fromTexture(placeholderTexture);
		var entry = new TextureStreamEntry(this, id, published, logicalWidth, logicalHeight);
		entry.index = entryIds.length;
		entries.set(id, entry);
		entryIds.push(id);
		entryIndexById.set(id, entry.index);
		dispatchChange(TextureResourceChangeType.ENTRY_ADDED, entry);
		return entry;
	}

	private function createLoadedTextureFromSnapshot(source:TextureStreamSource):TextureStreamLoadedTexture
	{
		var resolvedOptions = source.textureOptions != null ? source.textureOptions.clone() : options.defaultTextureOptions.clone();
		var owner = Texture.fromPixels(source.nativeWidth, source.nativeHeight, source.snapshotPixels, resolvedOptions);
		var texture = owner;
		if (source.snapshotFrame != null)
		{
			texture = Texture.fromTexture(owner, new Rectangle(0.0, 0.0, source.visibleWidth, source.visibleHeight), source.snapshotFrame.clone());
		}
		return new TextureStreamLoadedTexture(owner, texture, source.estimatedBytes > 0 ? source.estimatedBytes : estimateResidentBytes(owner));
	}

	private function createPathSource(id:String, level:Int, path:String, logicalWidth:Null<Float>, logicalHeight:Null<Float>, textureOptions:TextureOptions,
			estimatedBytes:Float):TextureStreamSource
	{
		var source = new TextureStreamSource(level, TextureStreamSourceKind.PATH);
		source.path = path;
		source.tempName = buildTempLoadName(id, level);
		source.textureOptions = textureOptions != null ? textureOptions.clone() : options.defaultTextureOptions.clone();
		source.logicalWidth = logicalWidth != null ? logicalWidth : 0.0;
		source.logicalHeight = logicalHeight != null ? logicalHeight : 0.0;
		source.estimatedBytes = estimatedBytes >= 0 ? estimatedBytes : estimateSourceBytesFromLogicalSize(source.logicalWidth, source.logicalHeight, source.textureOptions);
		source.debugId = id;
		return source;
	}

	private function createSnapshotSourceFromBitmapData(level:Int, bitmapData:BitmapData):TextureStreamSource
	{
		var source = new TextureStreamSource(level, TextureStreamSourceKind.SNAPSHOT);
		source.textureOptions = options.defaultTextureOptions != null ? options.defaultTextureOptions.clone() : new TextureOptions();
		source.textureOptions.premultipliedAlpha = bitmapData.premultipliedAlpha;
		source.snapshotPixels = bitmapData.getPixels(bitmapData.rect);
		source.nativeWidth = bitmapData.width;
		source.nativeHeight = bitmapData.height;
		source.visibleWidth = source.nativeWidth / source.textureOptions.scale;
		source.visibleHeight = source.nativeHeight / source.textureOptions.scale;
		source.logicalWidth = source.visibleWidth;
		source.logicalHeight = source.visibleHeight;
		source.estimatedBytes = estimateTextureBytes(source.nativeWidth, source.nativeHeight, source.textureOptions.mipMapping);
		return source;
	}

	private function createSnapshotSourceFromTexture(level:Int, texture:Texture):TextureStreamSource
	{
		if (texture.data != null && texture.data.isCompressed())
		{
			throw new ArgumentError("TextureStream.addTexture does not accept compressed textures. Register a file path or AssetRef<Texture> instead.");
		}

		var bitmapData = texture.toBitmapData(false);
		var source:TextureStreamSource = null;
		var caught:Dynamic = null;
		try
		{
			source = new TextureStreamSource(level, TextureStreamSourceKind.SNAPSHOT);
			var sourceOptions = texture.data != null && texture.data.options != null ? texture.data.options.clone() : options.defaultTextureOptions.clone();
			source.textureOptions = sourceOptions;
			source.snapshotPixels = bitmapData.getPixels(bitmapData.rect);
			source.nativeWidth = bitmapData.width;
			source.nativeHeight = bitmapData.height;
			source.visibleWidth = texture.region.width;
			source.visibleHeight = texture.region.height;
			source.logicalWidth = texture.frameWidth;
			source.logicalHeight = texture.frameHeight;
			source.snapshotFrame = texture.frame != null ? texture.frame.clone() : null;
			source.estimatedBytes = estimateTextureBytes(source.nativeWidth, source.nativeHeight, source.textureOptions.mipMapping);
		}
		catch (error:Dynamic)
		{
			caught = error;
		}
		bitmapData.dispose();
		if (caught != null) throw caught;
		return source;
	}

	private function dispatchChange(changeType:TextureResourceChangeType, ?entry:TextureStreamEntry, previousResidentLevel:Int = -1, ?error:Dynamic):Void
	{
		dispatchEvent(new TextureStreamEvent(this, changeType, entry, previousResidentLevel, error));
	}

	private function disposeLoadedTexture(loaded:TextureStreamLoadedTexture):Void
	{
		if (loaded == null) return;
		// A `null` owner marks a backing texture the stream does not own (for example an
		// `AssetManager`-owned asset-ref texture). Those are reclaimed only by their real owner, so
		// disposing here would double-free. Only dispose stream-owned backing textures.
		if (loaded.upload != null) loaded.upload.cancel();
		else if (loaded.lease != null) loaded.lease.release();
		else if (loaded.owner != null) loaded.owner.dispose();
	}

	private function disposeSource(source:TextureStreamSource):Void
	{
		if (source == null) return;
		if (source.pendingUpload != null) { source.pendingUpload.cancel(); source.pendingUpload = null; }
		if (source.pendingLease != null) { source.pendingLease.release(); source.pendingLease = null; }
		if (assetManager != null && source.tempName != null)
		{
			assetManager.removeBitmapData(source.tempName, false);
			assetManager.removeBytes(source.tempName);
		}
		source.snapshotPixels = null;
	}

	private inline function ensureActive():Void
	{
		if (disposed) throw new StateError("TextureStream has been disposed.");
	}

	private function ensureEntryTarget(entry:TextureStreamEntry):Void
	{
		if (disposed || entry == null || !entry.available || entry.loading) return;
		var targetLevel = getActiveTargetLevel(entry);
		if (targetLevel < 0) return;

		if (entry.resident && entry.residentLevel <= targetLevel)
		{
			clearPendingPrefetchIfSatisfied(entry);
			if (options.mode == TextureStreamMode.AUTOMATIC) enforceBudget();
			return;
		}

		var loadLevel = targetLevel;
		if (options.progressiveLoading)
		{
			if (entry.resident)
			{
				var nextBetter = findNextBetterLevel(entry, entry.residentLevel, targetLevel);
				if (nextBetter >= 0) loadLevel = nextBetter;
			}
			else
			{
				var coarsest = getCoarsestLevel(entry);
				if (coarsest >= 0 && coarsest > targetLevel) loadLevel = coarsest;
			}
		}

		startLoad(entry, loadLevel);
	}

	private function estimateResidentBytes(texture:Texture):Float
	{
		if (texture == null || texture.data == null) return 0;
		if (texture.data.uploadSpec != null) return texture.data.uploadSpec.byteLength;
		if (texture.data.isCompressed())
		{
			return texture.data.compressed != null ? texture.data.compressed.totalBytes : 0;
		}
		return estimateTextureBytes(texture.nativeWidth, texture.nativeHeight, texture.data.usesMipMapping());
	}

	private function estimateSourceBytesFromLogicalSize(logicalWidth:Float, logicalHeight:Float, options:TextureOptions):Float
	{
		if (logicalWidth <= 0.0 || logicalHeight <= 0.0) return 0;
		var activeOptions = options != null ? options : this.options.defaultTextureOptions;
		var scale = activeOptions != null && activeOptions.scale > 0.0 ? activeOptions.scale : 1.0;
		var width = Std.int(Math.ceil(logicalWidth * scale));
		var height = Std.int(Math.ceil(logicalHeight * scale));
		return estimateTextureBytes(width, height, activeOptions != null && activeOptions.mipMapping);
	}

	private static function estimateTextureBytes(width:Int, height:Int, mipMapping:Bool):Float
	{
		if (width <= 0 || height <= 0) return 0.0;
		var base = 4.0 * width * height;
		if (!mipMapping) return base;
		return Math.fceil(base * 4.0 / 3.0);
	}

	private inline function exceedsBudget():Bool
	{
		return (options.maxResidentEntries > 0 && residentCount > options.maxResidentEntries)
			|| (options.maxResidentBytes > 0 && residentBytes > options.maxResidentBytes);
	}

	private function findEvictionCandidate(skipped:Map<String, Bool>):TextureStreamEntry
	{
		var candidate:TextureStreamEntry = null;
		for (id in entryIds)
		{
			if (skipped != null && skipped.exists(id)) continue;
			var entry = entries.get(id);
			if (entry == null || !entry.resident || entry.requestCount > 0) continue;
			if (candidate == null || entry.lastTouchTick < candidate.lastTouchTick) candidate = entry;
		}
		return candidate;
	}

	private function findNextBetterLevel(entry:TextureStreamEntry, currentLevel:Int, targetLevel:Int):Int
	{
		var next = -1;
		for (level in entry.sourceLevels)
		{
			if (level >= currentLevel) continue;
			if (level < targetLevel) continue;
			if (next < 0 || level > next) next = level;
		}
		return next >= 0 ? next : targetLevel;
	}

	private function getActiveTargetLevel(entry:TextureStreamEntry):Int
	{
		var target = -1;
		if (entry.requestCount > 0 && entry.requestedLevel >= 0) target = entry.requestedLevel;
		if (entry.prefetchLevel >= 0 && (target < 0 || entry.prefetchLevel < target)) target = entry.prefetchLevel;
		return target;
	}

	private function getCoarsestLevel(entry:TextureStreamEntry):Int
	{
		return entry != null && entry.sourceLevels.length > 0 ? entry.sourceLevels[entry.sourceLevels.length - 1] : -1;
	}

	private inline function getSource(entryId:String, level:Int):TextureStreamSource
	{
		var sourceMap = sourcesById.get(entryId);
		return sourceMap != null ? sourceMap.get(level) : null;
	}

	private static function insertLevel(levels:Array<Int>, level:Int):Void
	{
		var index = 0;
		while (index < levels.length && levels[index] < level)
		{
			index++;
		}
		levels.insert(index, level);
	}

	private static function isCompressedTexturePath(path:String):Bool
	{
		if (path == null || path.length == 0) return false;
		var extension = Path.extension(path).toLowerCase();
		return extension == "dds" || extension == "ktx" || extension == "ktx2";
	}

	private function loadAssetRefSource(source:TextureStreamSource, onComplete:TextureStreamLoadedTexture->Void, onError:Dynamic->Void,
			isCurrent:Void->Bool):Void
	{
		if (assetManager == null)
		{
			onError(new StateError("TextureStream asset-ref loads require an AssetManager."));
			return;
		}

		var lease:AssetTextureLease;
		try lease = assetManager.leaseTexture(source.ref, getUploadQueue(), runtime) catch (error:Dynamic)
		{
			onError(error);
			return;
		}
		source.pendingLease = lease;
		lease.ready = function(texture, path)
		{
			source.pendingLease = null;
			if (!isCurrent()) { lease.release(); return; }
			var entry = entries.get(source.debugId);
			entry.loadPath = path;
			if (source.logicalWidth <= 0.0) source.logicalWidth = texture.frameWidth;
			if (source.logicalHeight <= 0.0) source.logicalHeight = texture.frameHeight;
			if (source.estimatedBytes <= 0) source.estimatedBytes = estimateResidentBytes(texture);
			onComplete(new TextureStreamLoadedTexture(null, texture, source.estimatedBytes, null, lease));
		};
		lease.changed = function(texture, path)
		{
			var entry = !disposed ? entries.get(source.debugId) : null;
			if (entry == null || entry.residentLease != lease) return;
			entry.loadPath = path;
			entry.lastError = null;
			rebindTexture(entry.texture, texture);
			entry.revision++;
			dispatchChange(TextureResourceChangeType.RESIDENT_CHANGED, entry, entry.residentLevel);
		};
		lease.failed = function(error)
		{
			if (source.pendingLease == lease)
			{
				source.pendingLease = null;
				lease.release();
				if (isCurrent()) onError(error);
			}
			else
			{
				var entry = !disposed ? entries.get(source.debugId) : null;
				if (entry == null || entry.residentLease != lease) return;
				entry.lastError = error;
				dispatchChange(TextureResourceChangeType.LOAD_FAILED, entry, -1, error);
			}
		};
		lease.start();
		if (source.pendingLease == lease && isCurrent()) entries.get(source.debugId).loadPath = lease.loadPath;
	}

	private function getUploadQueue():TextureUploadQueue
	{
		if (!options.chunkedUploads) return null;
		if (options.uploadQueue != null) return options.uploadQueue;
		return runtime != null && Std.isOfType(runtime.getTextureGenerationContext(), gx.rendering.ITextureUploadContext)
			? runtime.textureUploads : null;
	}

	private function loadPathSource(source:TextureStreamSource, onComplete:TextureStreamLoadedTexture->Void, onError:Dynamic->Void,
			?isCurrent:Void->Bool, skipPngRows:Bool = false):Void
	{
		if (!skipPngRows && options.pngRowUploads && Path.extension(source.path).toLowerCase() == "png"
			&& tryLoadPngRows(source, onComplete, onError, isCurrent)) return;
		if (isCompressedTexturePath(source.path))
		{
			loadCompressedPathSource(source, onComplete, onError, isCurrent);
			return;
		}

		var completeFromBitmapData = function(bitmapData:BitmapData)
		{
			var texture:Texture = null;
			var loaded:TextureStreamLoadedTexture = null;
			var caught:Dynamic = null;
			try
			{
				texture = Texture.fromBitmapData(bitmapData, source.textureOptions);
				if (source.logicalWidth <= 0.0) source.logicalWidth = texture.frameWidth;
				if (source.logicalHeight <= 0.0) source.logicalHeight = texture.frameHeight;
				if (source.estimatedBytes <= 0) source.estimatedBytes = estimateResidentBytes(texture);
				loaded = new TextureStreamLoadedTexture(texture, texture,
					source.estimatedBytes > 0 ? source.estimatedBytes : estimateResidentBytes(texture));
			}
			catch (error:Dynamic)
			{
				if (texture != null) texture.dispose();
				caught = error;
			}
			if (bitmapData != null) bitmapData.dispose();
			// Outside of the above: a listener that throws doesn't make it a failed load, and the texture is in use by then
			if (loaded != null) onComplete(loaded);
			else onError(caught);
		};

		// It may arrive once this is disposed
		var assets = assetManager;
		if (assets != null)
		{
			assets.fetchBitmapData(source.tempName, source.path, function(bitmapData)
			{
				assets.removeBitmapData(source.tempName, false);
				completeFromBitmapData(bitmapData);
			}, function(error:Dynamic)
			{
				assets.removeBitmapData(source.tempName, false);
				onError(error);
			});
			return;
		}

		BitmapData.loadFromFile(source.path).onComplete(completeFromBitmapData).onError(onError);
	}

	private function tryLoadPngRows(source:TextureStreamSource, onComplete:TextureStreamLoadedTexture->Void,
			onError:Dynamic->Void, isCurrent:Void->Bool):Bool {
		var entry = entries.get(source.debugId);
		function fallback(reason:String):Void {
			if (entry != null) { entry.loadPath = "whole-payload"; entry.fallbackReason = reason; }
		}
		var queue = getUploadQueue();
		var creation = source.textureOptions;
		if (!PngRowDecoder.supported || queue == null || assetManager == null) {
			fallback("Native PNG row decoder, resolved byte source, and upload queue are required."); return false;
		}
		if (creation.mipMapping || creation.repeat || creation.forcePotTexture || creation.optimizeForRenderToTexture
			|| !queue.supportsUpload(new gx.rendering.TextureUploadSpec(1, 1))) {
			fallback("Texture options or render context require the whole-image path."); return false;
		}
		assetManager.openByteSource(source.path, function(input) {
			if (isCurrent != null && !isCurrent()) { input.close(); return; }
			var ticket:TextureUploadTicket = null;
			try {
				ticket = queue.enqueuePng(input, creation, function(completed) {
					source.pendingUpload = null;
					if (source.logicalWidth <= 0) source.logicalWidth = completed.spec.width / creation.scale;
					if (source.logicalHeight <= 0) source.logicalHeight = completed.spec.height / creation.scale;
					onComplete(new TextureStreamLoadedTexture(null, completed.texture, completed.spec.byteLength, completed));
				}, function(error) {
					if (isCurrent != null && !isCurrent()) return;
					source.pendingUpload = null;
					if (ticket != null && !ticket.sourcePrepared && Std.isOfType(error, gx.textures.PngRowDecoder.PngRowUnsupported)) {
						fallback(Std.string(error)); loadPathSource(source, onComplete, onError, isCurrent, true);
					} else onError(error);
				}, function() {
					if (disposed || entries.get(source.debugId) != entry) return;
					if (entry.residentUpload == ticket) releaseResident(entry, true, TextureResourceChangeType.EVICTED);
					if (source.pendingUpload == ticket) {
						source.pendingUpload = null; entry.loadingToken++; entry.loading = false; entry.loadingLevel = -1;
						if (loadingCount > 0) loadingCount--;
					}
					ensureEntryTarget(entry);
				}, function(ready, failed) assetManager.openByteSource(source.path, ready, failed));
			} catch (error:Dynamic) {
				if (Std.isOfType(error, gx.textures.PngRowDecoder.PngRowUnsupported)) {
					fallback(Std.string(error)); loadPathSource(source, onComplete, onError, isCurrent, true);
				} else onError(error);
				return;
			}
			source.pendingUpload = ticket;
			if (entry != null) { entry.loadPath = "png-rows"; entry.fallbackReason = null; }
		}, onError);
		return true;
	}

	/**
	 * Whole-payload compressed loads follow their asset manager's `releaseCompressedTextureBytes`: the blocks go once on
	 * the GPU and a new render context reads the file again, as the asset manager's own compressed loads do.
	 */
	private function releaseCompressedAfterUpload(texture:Texture, path:String):Void
	{
		#if sys
		if (assetManager != null && assetManager.releaseCompressedTextureBytes) assetManager.keepCompressedBytesOnFile(texture, path);
		#end
	}

	private function loadCompressedPathSource(source:TextureStreamSource, onComplete:TextureStreamLoadedTexture->Void, onError:Dynamic->Void,
			?isCurrent:Void->Bool):Void
	{
		if (Path.extension(source.path).toLowerCase() == "ktx2")
		{
			var opened = function(input:gx.assets.IAssetByteSource)
			{
				if (isCurrent != null && !isCurrent()) { input.close(); return; }
				var texture:Texture = null;
				try
				{
					var queue = getUploadQueue();
					var reader = new Ktx2Reader(input, queue != null ? queue.metadataBytes : 1048576);
					var index = source.containerLevel >= 0 ? source.containerLevel : 0;
					var info = reader.level(index);
					if (queue != null && input.streaming && queue.supportsUpload(new gx.rendering.TextureUploadSpec(info.width, info.height,
						null, reader.family, reader.internalFormat))
						&& (source.containerLevel >= 0 || reader.family == gx.assets.PackedTextureVariantFamily.RAW || reader.levelCount == 1)
						&& !source.textureOptions.mipMapping && !source.textureOptions.repeat && !source.textureOptions.forcePotTexture
						&& !source.textureOptions.optimizeForRenderToTexture)
					{
						var entry = entries.get(source.debugId);
						if (source.logicalWidth <= 0) source.logicalWidth = reader.width / source.textureOptions.scale;
						if (source.logicalHeight <= 0) source.logicalHeight = reader.height / source.textureOptions.scale;
						if (entry != null) applyLogicalSize(entry, source.logicalWidth, source.logicalHeight);
						var ticket:TextureUploadTicket = null;
						ticket = queue.enqueueParsedKtx2(input, reader, index, source.textureOptions, function(completed)
						{
							source.pendingUpload = null;
							onComplete(new TextureStreamLoadedTexture(null, completed.texture, completed.spec.byteLength, completed));
						}, function(error)
						{
							source.pendingUpload = null; onError(error);
						}, function()
						{
							if (disposed || entries.get(source.debugId) != entry) return;
							if (entry.residentUpload == ticket) releaseResident(entry, true, TextureResourceChangeType.EVICTED);
							if (source.pendingUpload == ticket)
							{
								source.pendingUpload = null; entry.loadingToken++; entry.loading = false; entry.loadingLevel = -1;
								if (loadingCount > 0) loadingCount--;
							}
							ensureEntryTarget(entry);
						}, source.logicalWidth, source.logicalHeight,function(ready,failed)assetManager.openByteSource(source.path,ready,failed));
						source.pendingUpload = ticket;
						if (entry != null) entry.loadPath = reader.family == gx.assets.PackedTextureVariantFamily.RAW ? "rgba8-strips" : "compressed-blocks";
						return;
					}
					var fallbackEntry = entries.get(source.debugId);
					if (fallbackEntry != null) fallbackEntry.loadPath = "whole-payload";
					var resolved = source.textureOptions.clone();
					if (source.containerLevel >= 0)
					{
						var logicalWidth = source.logicalWidth > 0 ? source.logicalWidth : reader.width / resolved.scale;
						var logicalHeight = source.logicalHeight > 0 ? source.logicalHeight : reader.height / resolved.scale;
						var mip = reader.level(index);
						resolved.scale = mip.width / logicalWidth;
						// One Texture scale cannot represent two unequal ratios (odd mip dimensions).
						if (Math.abs(mip.height / resolved.scale - logicalHeight) > 0.0001)
							throw new StateError("KTX2 mip cannot preserve logical aspect ratio at this resolution.");
						source.logicalWidth = logicalWidth; source.logicalHeight = logicalHeight;
					}
					texture = Texture.fromKtx2Reader(reader, index, source.containerLevel < 0, resolved);
					input.close();
					releaseCompressedAfterUpload(texture, source.path);
					if (source.logicalWidth <= 0) source.logicalWidth = texture.frameWidth;
					if (source.logicalHeight <= 0) source.logicalHeight = texture.frameHeight;
				}
				catch (error:Dynamic) { input.close(); if (texture != null) texture.dispose(); onError(error); return; }
				onComplete(new TextureStreamLoadedTexture(texture, texture, estimateResidentBytes(texture)));
			};
			if (assetManager != null) assetManager.openByteSource(source.path, opened, onError);
			else onError(new StateError("KTX2 stream loads require an AssetManager for source resolution."));
			return;
		}
		var completeFromBytes = function(bytes:Bytes)
		{
			var texture:Texture = null;
			var loaded:TextureStreamLoadedTexture;
			try
			{
				texture = Texture.fromCompressedBytes(bytes, source.path, source.textureOptions);
				releaseCompressedAfterUpload(texture, source.path);
				if (source.logicalWidth <= 0.0) source.logicalWidth = texture.frameWidth;
				if (source.logicalHeight <= 0.0) source.logicalHeight = texture.frameHeight;
				if (source.estimatedBytes <= 0) source.estimatedBytes = estimateResidentBytes(texture);
				loaded = new TextureStreamLoadedTexture(texture, texture,
					source.estimatedBytes > 0 ? source.estimatedBytes : estimateResidentBytes(texture));
			}
			catch (error:Dynamic)
			{
				if (texture != null) texture.dispose();
				onError(error);
				return;
			}
			onComplete(loaded);
		};

		var assets = assetManager;
		if (assets != null)
		{
			assets.fetchBytes(source.tempName, source.path, function(bytes)
			{
				assets.removeBytes(source.tempName);
				completeFromBytes(bytes);
			}, function(error:Dynamic)
			{
				assets.removeBytes(source.tempName);
				onError(error);
			});
			return;
		}

		#if sys
		var bytes:Bytes;
		try
		{
			bytes = sys.io.File.getBytes(source.path);
		}
		catch (error:Dynamic)
		{
			onError(error);
			return;
		}
		completeFromBytes(bytes);
		#else
		onError(new StateError("TextureStream compressed path loads require an AssetManager on this target."));
		#end
	}

	private function onLoadFailed(entryId:String, token:Int, error:Dynamic):Void
	{
		var entry = entries != null ? entries.get(entryId) : null;
		if (entry == null || entry.loadingToken != token)
		{
			return;
		}

		entry.loading = false;
		entry.loadingLevel = -1;
		entry.lastError = error;
		if (loadingCount > 0) loadingCount--;
		dispatchChange(TextureResourceChangeType.LOAD_FAILED, entry, -1, error);
		if (options.mode == TextureStreamMode.AUTOMATIC) enforceBudget();
	}

	private function onLoadSucceeded(entryId:String, sourceLevel:Int, token:Int, loaded:TextureStreamLoadedTexture):Void
	{
		var entry = entries != null ? entries.get(entryId) : null;
		if (entry == null || entry.loadingToken != token || disposed)
		{
			disposeLoadedTexture(loaded);
			return;
		}

		entry.loading = false;
		entry.loadingLevel = -1;
		if (loadingCount > 0) loadingCount--;
		applyLoadedResident(entry, sourceLevel, loaded);
		clearPendingPrefetchIfSatisfied(entry);
		ensureEntryTarget(entry);
		if (options.mode == TextureStreamMode.AUTOMATIC) enforceBudget();
	}

	private function rebindTexture(target:Texture, source:Texture):Void
	{
		if (target == null || source == null) return;
		@:privateAccess
		{
			target.ownData = source.data;
			target.ownRegion = source.region != null ? source.region.clone() : null;
			target.frame = source.frame != null ? source.frame.clone() : null;
			target.rotated = source.rotated;
			target.flipX = source.flipX;
			target.flipY = source.flipY;
		}
		if (runtime != null) runtime.__invalidateStreamBacking();
	}

	private function reindexEntries():Void
	{
		for (index in 0...entryIds.length)
		{
			var id = entryIds[index];
			entryIndexById.set(id, index);
			var entry = entries.get(id);
			if (entry != null) entry.index = index;
		}
	}

	private function registerSource(id:String, source:TextureStreamSource):Void
	{
		validateEntryId(id);
		validateLevel(source.level);
		var entry = entries.get(id);
		if (entry == null)
		{
			entry = createEntry(id, source.logicalWidth, source.logicalHeight);
		}
		addSourceLevel(entry, source);
	}

	private function releaseResident(entry:TextureStreamEntry, rebindToPlaceholder:Bool, changeType:TextureResourceChangeType):Bool
	{
		if (entry == null || !entry.resident) return false;

		var previousResidentLevel = entry.residentLevel;
		var previousBytes = entry.residentBytes;
		if (entry.residentUpload != null) entry.residentUpload.cancel();
		else if (entry.residentLease != null) entry.residentLease.release();
		else if (entry.residentOwner != null)
		{
			entry.residentOwner.dispose();
		}

		entry.residentOwner = null;
		entry.residentUpload = null;
		entry.residentLease = null;
		entry.resident = false;
		entry.residentLevel = -1;
		entry.residentBytes = 0.0;
		residentCount = residentCount > 0 ? residentCount - 1 : 0;
		residentBytes -= previousBytes;
		if (residentBytes < 0.0) residentBytes = 0.0;
		if (rebindToPlaceholder) rebindTexture(entry.texture, placeholderTexture);
		entry.revision++;
		if (changeType != null) dispatchChange(changeType, entry, previousResidentLevel);
		return true;
	}

	private function removeInternal(id:String, dispatchRemoval:Bool):Void
	{
		var entry = entries.get(id);
		if (entry == null) return;
		cancelPendingUpload(entry);

		if (entry.loading)
		{
			entry.loadingToken++;
			entry.loading = false;
			entry.loadingLevel = -1;
			if (loadingCount > 0) loadingCount--;
		}

		if (entry.resident)
		{
			releaseResident(entry, true, null);
		}
		else if (entry.texture != null)
		{
			rebindTexture(entry.texture, placeholderTexture);
		}

		var sourceMap = sourcesById.get(id);
		if (sourceMap != null)
		{
			for (level in sourceMap.keys())
			{
				disposeSource(sourceMap.get(level));
			}
		}
		sourcesById.remove(id);
		entries.remove(id);
		entryIndexById.remove(id);
		if (entry.index >= 0 && entry.index < entryIds.length)
		{
			entryIds.splice(entry.index, 1);
		}
		reindexEntries();
		if (dispatchRemoval) dispatchChange(TextureResourceChangeType.ENTRY_REMOVED, entry);
		entry.__detach();
	}

	private function requireEntry(id:String, action:String):TextureStreamEntry
	{
		var entry = entries.get(id);
		if (entry == null)
		{
			throw new ArgumentError("TextureStream." + action + " requires a registered entry id. Missing entry: `" + id + "`.");
		}
		return entry;
	}

	private function resolveRequestedLevel(entry:TextureStreamEntry, requestedLevel:Int):Int
	{
		if (entry == null || entry.sourceLevels.length == 0)
		{
			throw new StateError("TextureStream entry `" + (entry != null ? entry.id : "unknown") + "` does not have any source levels.");
		}

		if (requestedLevel < 0) return entry.sourceLevels[0];
		for (level in entry.sourceLevels)
		{
			if (level == requestedLevel) return level;
			if (level > requestedLevel) return level;
		}
		return entry.sourceLevels[entry.sourceLevels.length - 1];
	}

	private function startLoad(entry:TextureStreamEntry, sourceLevel:Int):Void
	{
		var source = getSource(entry.id, sourceLevel);
		if (source == null) throw new StateError("TextureStream entry `" + entry.id + "` does not have level " + sourceLevel + ".");

		entry.loading = true;
		entry.loadPath = "whole-payload";
		entry.fallbackReason = null;
		entry.loadingLevel = sourceLevel;
		entry.loadingToken = ++tokenSeed;
		loadingCount++;
		dispatchChange(TextureResourceChangeType.LOAD_STARTED, entry);

		var activeToken = entry.loadingToken;
		switch (source.kind)
		{
			case SNAPSHOT:
				var loaded:TextureStreamLoadedTexture;
				try
				{
					loaded = createLoadedTextureFromSnapshot(source);
				}
				catch (error:Dynamic)
				{
					onLoadFailed(entry.id, activeToken, error);
					return;
				}
				onLoadSucceeded(entry.id, sourceLevel, activeToken, loaded);

			case PATH:
				loadPathSource(source, function(loaded)
				{
					onLoadSucceeded(entry.id, sourceLevel, activeToken, loaded);
				}, function(error:Dynamic)
				{
					onLoadFailed(entry.id, activeToken, error);
				}, function() return !disposed && entries.get(entry.id) == entry && entry.loadingToken == activeToken);

			case ASSET_REF:
				loadAssetRefSource(source, function(loaded)
				{
					onLoadSucceeded(entry.id, sourceLevel, activeToken, loaded);
				}, function(error:Dynamic)
				{
					onLoadFailed(entry.id, activeToken, error);
				}, function() return !disposed && entries.get(entry.id) == entry && entry.loadingToken == activeToken);
		}
	}

	private function cancelPendingUpload(entry:TextureStreamEntry):Bool
	{
		if (!entry.loading) return false;
		var source = getSource(entry.id, entry.loadingLevel);
		if (source == null) return false;
		if (source.pendingLease != null)
		{
			source.pendingLease.release();
			source.pendingLease = null;
		}
		else
		{
			if (source.path == null || (Path.extension(source.path).toLowerCase() != "ktx2"
				&& !(options.pngRowUploads && Path.extension(source.path).toLowerCase() == "png"))
				|| !options.chunkedUploads || (options.uploadQueue == null && runtime == null)) return false;
			if (source.pendingUpload != null) { source.pendingUpload.cancel(); source.pendingUpload = null; }
		}
		entry.loadingToken++; entry.loading = false; entry.loadingLevel = -1;
		if (loadingCount > 0) loadingCount--;
		return true;
	}

	private function touchEntry(entry:TextureStreamEntry):Void
	{
		entry.lastTouchTick = ++touchTickSeed;
	}

	private function validateEntryId(id:String):Void
	{
		if (id == null || id.length == 0)
		{
			throw new ArgumentError("TextureStream entry id must not be empty.");
		}
	}

	private function validateLevel(level:Int):Void
	{
		if (level < 0) throw new ArgumentError("TextureStream levels must be zero or greater.");
	}
}

private enum TextureStreamSourceKind
{
	SNAPSHOT;
	PATH;
	ASSET_REF;
}

private class TextureStreamSource
{
	public var pendingUpload:TextureUploadTicket;
	public var pendingLease:AssetTextureLease;
	public var containerLevel:Int = -1;
	public var debugId:String;
	public var estimatedBytes:Float = 0.0;
	public var kind:TextureStreamSourceKind;
	public var level:Int;
	public var logicalHeight:Float = 0.0;
	public var logicalWidth:Float = 0.0;
	public var nativeHeight:Int = 0;
	public var nativeWidth:Int = 0;
	public var path:String;
	public var ref:AssetRef<Texture>;
	public var snapshotFrame:Rectangle;
	public var snapshotPixels:Bytes;
	public var tempName:String;
	public var textureOptions:TextureOptions;
	public var visibleHeight:Float = 0.0;
	public var visibleWidth:Float = 0.0;

	public function new(level:Int, kind:TextureStreamSourceKind)
	{
		this.level = level;
		this.kind = kind;
	}
}

private class TextureStreamLoadedTexture
{
	public var upload:TextureUploadTicket;
	public var lease:AssetTextureLease;
	public var bytes(default, null):Float;

	/**
	 * Backing texture owned by this stream. Shared typed textures use their lease instead.
	 */
	public var owner(default, null):Texture;

	/** Texture to bind to the entry's published handle. May be a view that shares `owner`'s data. */
	public var texture(default, null):Texture;

	public function new(owner:Texture, texture:Texture, bytes:Float, ?upload:TextureUploadTicket, ?lease:AssetTextureLease)
	{
		this.upload = upload;
		this.lease = lease;
		this.owner = owner;
		this.texture = texture;
		this.bytes = bytes;
	}
}
