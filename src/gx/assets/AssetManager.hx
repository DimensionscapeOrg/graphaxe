package gx.assets;

import haxe.CallStack;
import haxe.io.Bytes;
import haxe.Json;
import haxe.ds.IntMap;
import haxe.ds.ObjectMap;
import gx.assets._internal.PackedAssetBackend;
import gx.assets._internal.AssetTextureLease;
import gx.assets._internal.AssetTextureLease.SharedAssetTexture;
import gx.runtime.GraphaxeRuntime;
import gx.textures.TextureUploadQueue;
import gx.audio.AudioEngine;
import gx.audio.AudioVoice;
import gx.audio.ISound;
import gx.audio.PlaybackOptions;
import gx.audio.Sound;
import gx.audio.SoundChannel;
import gx.audio.SoundTransform;
import gx.display.BitmapData;
import gx.errors.AssetError;
import gx.rendering.RenderContext;
import gx.text.BitmapFont;
import gx.text.Font;
import gx.textures.Texture;
import gx.textures.TextureAtlas;
import gx.textures.TextureArrayFamily;
import gx.textures.Tileset;

/**
 * Central runtime cache and loading facade for Graphaxe assets.
 *
 * The manager can serve direct string-based lookups, generated typed refs, and bundle-based
 * preloading from a generated {@link AssetCatalog}.
 */
class AssetManager
{
	private var audioEngine:AudioEngine;
	private var backend:IAssetBackend;
	private var sourceBackend:IAssetBackend;
	private var packBackend:PackedAssetBackend;
	private var bundlePins:IntMap<Int> = new IntMap();
	private var atlases:Map<String, TextureAtlas> = new Map();
	private var bitmapFonts:Map<String, BitmapFont> = new Map();
	private var bitmapData:Map<String, BitmapData> = new Map();
	private var bytesData:Map<String, Bytes> = new Map();
	private var catalogValue:AssetCatalog;
	private var decodedData:IntMap<Dynamic> = new IntMap();
	private var defaultLoadOperation:AssetLoadOperation;
	private var disposed:Bool = false;
	private var fonts:Map<String, Font> = new Map();
	private var jsonData:Map<String, Dynamic> = new Map();
	private var lastCatalogChangeContext:String = null;
	private var lastKnownCatalogValue:AssetCatalog;
	private var manifests:Map<String, AssetManifest> = new Map();
	private var particleEffects:Map<String, ParticleEffectAsset> = new Map();
	private var pendingLoads:IntMap<Array<PendingTypedLoad>> = new IntMap();
	private var renderContext:RenderContext;
	private var residentPins:IntMap<Int> = new IntMap();
	private var sounds:Map<String, ISound> = new Map();
	private var sharedTextures:Map<String, SharedAssetTexture> = new Map();
	private var texts:Map<String, String> = new Map();
	private var textures:Map<String, Texture> = new Map();
	private var textureArrayFamilies:Map<String, TextureArrayFamily> = new Map();
	private var tilesets:Map<String, Tileset> = new Map();
	private var xmlData:Map<String, Xml> = new Map();

	/** Active asset catalog used for typed ref resolution. */
	public var catalog(get, never):AssetCatalog;
	/** Whether the default queue loader is currently processing items. */
	public var isQueueActive(get, never):Bool;
	/** Number of items still queued on the default load operation. */
	public var queuedItemCount(get, never):Int;
	/**
	 * Native only: compressed textures (BC7, ASTC) loaded from files drop their encoded bytes once they are on the GPU,
	 * and render contexts read the file again when they need them (a context loss, a second upload). Saves a CPU copy
	 * of every page; costs a synchronous file read in those cases. Set before loading.
	 */
	public var releaseCompressedTextureBytes:Bool = false;

	/**
	 * Native targets, with `releaseCompressedTextureBytes`: a DDS texture loads its header only (format and level
	 * sizes), and its blocks are read from the file when a render context uploads it, then released. Loading a set of
	 * compressed pages then holds none of their blocks; each is read, uploaded and let go in turn.
	 */
	public var deferCompressedTextureBytes:Bool = false;

	/**
	 * Creates a new asset manager.
	 *
	 * @param backend Optional backend used for loading external assets.
	 * @param audioEngine Optional audio engine used to attach loaded `Sound` instances.
	 */
	public function new(?backend:IAssetBackend, ?audioEngine:AudioEngine)
	{
		this.backend = this.sourceBackend = backend;
		this.audioEngine = audioEngine;
		defaultLoadOperation = new AssetLoadOperation(this);
	}

	/**
	 * Replaces the low-level asset backend.
	 *
	 * @param value Backend used for future external loads.
	 */
	public function setBackend(value:IAssetBackend):Void
	{
		if (value == sourceBackend) return;
		sourceBackend = value;
		refreshPackBackend();
	}

	private function refreshPackBackend():Void
	{
		if (packBackend != null) packBackend.dispose();
		packBackend = null;
		backend = sourceBackend;
		if (backend != null && !disposed && catalogValue != null && catalogValue.packedPaths.keys().hasNext())
			backend = packBackend = new PackedAssetBackend(sourceBackend, catalogValue.packedPaths);
	}

	/**
	 * Replaces the audio engine used for loaded `Sound` assets.
	 *
	 * Existing loaded `Sound` instances are rebound to the new engine.
	 *
	 * @param value Audio engine to attach to loaded sounds.
	 */
	public function setAudioEngine(value:AudioEngine):Void
	{
		audioEngine = value;
		for (sound in sounds)
		{
			attachSoundEngine(sound);
		}
	}

	/**
	 * Assigns the render context used for packed texture capability checks.
	 *
	 * @param value Current render context, or `null` when not available.
	 */
	public function setRenderContext(value:RenderContext):Void
	{
		renderContext = value;
	}

	/**
	 * Replaces the active asset catalog and rebuilds decoded entry cache state.
	 *
	 * @param value Catalog used for typed ref resolution.
	 */
	public function setCatalog(value:AssetCatalog):Void
	{
		disposed = false;
		if (value != null)
		{
			lastKnownCatalogValue = value;
		}
		lastCatalogChangeContext = describeCatalogChange(value != null ? "setCatalog(" + value.packageName + ")" : "setCatalog(null)");
		if (catalogValue != value)
		{
			catalogValue = value;
			refreshPackBackend();
		}
		decodedData = new IntMap();
		refreshAllDecodedCache();
	}

	/**
	 * Resolves a logical asset path into an untyped asset reference.
	 *
	 * @param path Logical asset path from the generated catalog tree.
	 * @return A valid asset reference or an invalid ref when the path is unknown.
	 */
	public function resolve(path:String):AnyAssetRef
	{
		return catalogValue != null ? catalogValue.resolve(path) : cast -1;
	}

	/**
	 * Resolves a bundle name into a bundle reference.
	 *
	 * @param name Generated bundle name.
	 * @return A valid bundle reference or an invalid ref when the bundle is unknown.
	 */
	public function resolveBundle(name:String):AssetBundleRef
	{
		return catalogValue != null ? catalogValue.resolveBundle(name) : cast -1;
	}

	/** Looks up bundle metadata by name. */
	public function bundle(name:String):AssetCatalogBundle
	{
		return catalogValue != null ? catalogValue.bundle(name) : null;
	}

	/** Looks up entry metadata by logical path. */
	public function entry(path:String):AssetCatalogEntry
	{
		return catalogValue != null ? catalogValue.entry(path) : null;
	}

	/** Returns child catalog nodes beneath a logical path. */
	public function children(path:String = ""):Array<AssetCatalogNode>
	{
		return catalogValue != null ? catalogValue.children(path) : [];
	}

	/**
	 * Returns entries beneath a logical path.
	 *
	 * @param path Logical path to inspect.
	 * @param recursive When `true`, includes descendant entries.
	 */
	public function entriesAt(path:String = "", recursive:Bool = false):Array<AssetCatalogEntry>
	{
		return catalogValue != null ? catalogValue.entriesAt(path, recursive) : [];
	}

	/**
	 * Returns the currently cached value for a typed asset reference.
	 *
	 * This does not trigger loading.
	 *
	 * @param ref Typed asset reference.
	 * @return The cached asset value, or `null` when it has not been loaded.
	 */
	public function get<T>(ref:AssetRef<T>):T
	{
		var entry = requireEntry(ref);
		if (entry != null)
		{
			var value = getCachedEntryValue(entry);
			if (value != null && entry.kind == AssetKind.TEXTURE) keepSharedTextureCached(entry.logicalPath);
			return cast value;
		}
		if (ref.isValid()) throw createMissingRefError(ref, "get()");
		return null;
	}

	/**
	 * Returns diagnostic state for a typed asset reference.
	 *
	 * This is intended for framework diagnostics and sample probes rather than normal runtime use.
	 *
	 * @param ref Typed asset reference to inspect.
	 * @return Human-readable cache and catalog state.
	 */
	@:dox(hide)
	public function __describeRefState<T>(ref:AssetRef<T>):String
	{
		var parts:Array<String> = [];
		parts.push("refId=" + ref.id);
		parts.push("catalog=" + (catalogValue != null));
		parts.push("disposed=" + disposed);
		parts.push("queueActive=" + defaultLoadOperation.isActive);
		parts.push("queued=" + defaultLoadOperation.queuedItemCount);

		if (catalogValue == null)
		{
			appendLastKnownRefDiagnostics(parts, ref);
			return parts.join(", ");
		}

		parts.push("catalogPackage=" + catalogValue.packageName);
		parts.push("catalogEntries=" + catalogValue.entries.length);
		parts.push("catalogBundles=" + catalogValue.bundles.length);

		var entry = requireEntry(ref);
		if (entry == null)
		{
			parts.push("entry=null");
			parts.push("refValid=" + ref.isValid());
			return parts.join(", ");
		}

		var resident = getResidentEntry(entry);
		parts.push("entry=" + entry.logicalPath);
		parts.push("kind=" + Std.string(entry.kind));
		parts.push("runtime=" + entry.runtimePath);
		parts.push("cacheHint=" + Std.string(entry.cacheHint));

		if (resident != null)
		{
			parts.push("resident=" + resident.logicalPath);
			parts.push("residentKind=" + Std.string(resident.kind));
			parts.push("residentRuntime=" + resident.runtimePath);
			parts.push("residentPins=" + getInt(residentPins, resident.id));
			parts.push("pendingLoad=" + pendingLoads.exists(resident.id));
			appendBundleDiagnostics(parts, resident.id);
			appendResidentCacheDiagnostics(parts, entry, resident);
		}
		else
		{
			parts.push("resident=null");
		}

		return parts.join(", ");
	}

	/**
	 * Returns diagnostic state for a typed asset bundle reference.
	 *
	 * This is intended for framework diagnostics and sample probes rather than normal runtime use.
	 *
	 * @param bundle Typed asset bundle reference to inspect.
	 * @return Human-readable cache and catalog state.
	 */
	@:dox(hide)
	public function __describeBundleState(bundle:AssetBundleRef):String
	{
		var parts:Array<String> = [];
		parts.push("bundleId=" + bundle.id);
		parts.push("catalog=" + (catalogValue != null));
		parts.push("disposed=" + disposed);
		parts.push("queueActive=" + defaultLoadOperation.isActive);
		parts.push("queued=" + defaultLoadOperation.queuedItemCount);

		if (catalogValue == null)
		{
			appendLastKnownBundleDiagnostics(parts, bundle);
			return parts.join(", ");
		}

		parts.push("catalogPackage=" + catalogValue.packageName);
		parts.push("catalogEntries=" + catalogValue.entries.length);
		parts.push("catalogBundles=" + catalogValue.bundles.length);

		var bundleEntry = requireBundle(bundle);
		if (bundleEntry == null)
		{
			parts.push("bundle=null");
			parts.push("bundleValid=" + bundle.isValid());
			return parts.join(", ");
		}

		parts.push("bundle=" + bundleEntry.name);
		parts.push("bundleEntryCount=" + (bundleEntry.entryIds != null ? bundleEntry.entryIds.length : 0));
		parts.push("bundlePins=" + getInt(bundlePins, bundleEntry.id));
		return parts.join(", ");
	}

	/**
	 * Loads an asset reference asynchronously.
	 *
	 * @param ref Typed asset reference to load.
	 * @param onComplete Called with the resolved asset value.
	 * @param onError Optional error callback.
	 * @param policy Cache policy for this request.
	 * @throws AssetError If a backend is required but has not been configured.
	 */
	public function load<T>(ref:AssetRef<T>, onComplete:T->Void, ?onError:Dynamic->Void, policy:AssetLoadPolicy = AssetLoadPolicy.DEFAULT):Void
	{
		loadTyped(ref, onComplete, onError, policy, true);
	}

	private function loadTyped<T>(ref:AssetRef<T>, onComplete:T->Void, onError:Dynamic->Void, policy:AssetLoadPolicy, useShared:Bool):Void
	{
		var entry = requireEntry(ref);
		if (entry == null)
		{
			var error = ref.isValid() ? createMissingRefError(ref, "load()") : new AssetError("Cannot load an invalid asset ref.");
			if (onError != null) onError(error);
			else throw error;
			return;
		}

		if (useShared && policy != AssetLoadPolicy.BYPASS_CACHE && entry.kind == AssetKind.TEXTURE)
		{
			var shared = sharedTextures.get(entry.logicalPath);
			if (shared != null)
			{
				shared.loadCached(onComplete != null ? function(texture) onComplete(cast texture) : null, onError);
				return;
			}
		}

		var cached = policy != AssetLoadPolicy.BYPASS_CACHE ? cast getCachedEntryValue(entry) : null;
		if (cached != null)
		{
			if (onComplete != null) onComplete(cached);
			return;
		}

		var resident = getResidentEntry(entry);
		if (resident == null)
		{
			var error = new AssetError(describeRefLabel(ref) + " resolved to no resident asset during load(). " + __describeRefState(ref));
			if (onError != null) onError(error);
			else throw error;
			return;
		}

		var fail = onError != null ? onError : function(_:Dynamic) {};
		if (policy != AssetLoadPolicy.BYPASS_CACHE)
		{
			var pending = pendingLoads.get(resident.id);
			if (pending != null)
			{
				pending.push(new PendingTypedLoad(entry.id, function(value:Dynamic)
				{
					if (onComplete != null) onComplete(cast value);
				}, fail));
				return;
			}

			pendingLoads.set(resident.id, [new PendingTypedLoad(entry.id, function(value:Dynamic)
			{
				if (onComplete != null) onComplete(cast value);
			}, fail)]);
		}

		executeTypedLoad(entry, policy, function(value:Dynamic)
		{
			if (policy == AssetLoadPolicy.BYPASS_CACHE)
			{
				if (onComplete != null) onComplete(cast value);
				return;
			}

			var callbacks = pendingLoads.get(resident.id);
			pendingLoads.remove(resident.id);
			for (callback in (callbacks != null ? callbacks : []))
			{
				var requested = catalogValue != null ? catalogValue.getEntry(cast callback.requestedEntryId) : null;
				callback.complete(requested != null ? getCachedEntryValue(requested) : value);
			}
		}, function(error:Dynamic)
		{
			if (policy == AssetLoadPolicy.BYPASS_CACHE)
			{
				fail(error);
				return;
			}

			var callbacks = pendingLoads.get(resident.id);
			pendingLoads.remove(resident.id);
			for (callback in (callbacks != null ? callbacks : []))
			{
				callback.fail(error);
			}
		});
	}

	/**
	 * Loads every resident asset referenced by a bundle.
	 *
	 * @param bundle Bundle reference to prepare.
	 * @param onProgress Progress callback receiving completed count, total count, and ratio.
	 * @param onComplete Optional completion callback.
	 * @param onError Optional error callback.
	 * @param concurrency Maximum number of resident asset loads to process at once.
	 */
	public function prepare(bundle:AssetBundleRef, onProgress:Int->Int->Float->Void, ?onComplete:Void->Void, ?onError:Dynamic->Void, concurrency:Int = 1):Void
	{
		var bundleEntry = requireBundle(bundle);
		if (bundleEntry == null)
		{
			var error = bundle.isValid() ? createMissingBundleError(bundle, "prepare()") : new AssetError("Cannot prepare an invalid asset bundle ref.");
			if (onError != null) onError(error);
			else throw error;
			return;
		}

		var operation = createLoadOperation();
		operation.enqueueBundle(bundle);
		operation.load(onProgress, onComplete, onError, concurrency);
	}

	/**
	 * Pins a bundle's resident assets in cache.
	 *
	 * @param bundle Bundle reference to pin.
	 * @return The new bundle pin count.
	 */
	public function pin(bundle:AssetBundleRef):Int
	{
		var bundleEntry = catalogValue != null ? catalogValue.getBundle(bundle) : null;
		if (bundleEntry == null) return 0;

		var nextBundlePin = getInt(bundlePins, bundleEntry.id) + 1;
		bundlePins.set(bundleEntry.id, nextBundlePin);
		for (residentId in collectResidentIds(bundleEntry.entryIds))
		{
			residentPins.set(residentId, getInt(residentPins, residentId) + 1);
		}
		return nextBundlePin;
	}

	/**
	 * Releases a previously pinned bundle.
	 *
	 * Transient resident assets are evicted automatically when their pin count reaches zero.
	 *
	 * @param bundle Bundle reference to release.
	 * @return The remaining bundle pin count.
	 */
	public function release(bundle:AssetBundleRef):Int
	{
		var bundleEntry = catalogValue != null ? catalogValue.getBundle(bundle) : null;
		if (bundleEntry == null) return 0;

		if (getInt(bundlePins, bundleEntry.id) <= 0) return 0;

		var nextBundlePin = getInt(bundlePins, bundleEntry.id) - 1;
		if (nextBundlePin <= 0) bundlePins.remove(bundleEntry.id);
		else bundlePins.set(bundleEntry.id, nextBundlePin);

		for (residentId in collectResidentIds(bundleEntry.entryIds))
		{
			var nextResidentPin = getInt(residentPins, residentId) - 1;
			if (nextResidentPin <= 0)
			{
				residentPins.remove(residentId);
				var residentEntry = catalogValue != null ? catalogValue.getEntry(cast residentId) : null;
				if (residentEntry != null && residentEntry.cacheHint == AssetCacheHint.TRANSIENT)
				{
					var shared = sharedTextures.get(residentEntry.logicalPath);
					if (shared != null) shared.keepCached = false;
					evictResident(residentEntry);
				}
			}
			else residentPins.set(residentId, nextResidentPin);
		}

		return nextBundlePin > 0 ? nextBundlePin : 0;
	}

	/**
	 * Evicts the resident asset backing a typed reference when it is not pinned.
	 *
	 * @param ref Asset reference to evict.
	 * @return `true` if something was evicted.
	 */
	public function evict<T>(ref:AssetRef<T>):Bool
	{
		var entry = requireEntry(ref);
		return entry != null ? evictResident(getResidentEntry(entry)) : false;
	}

	/** Registers plain text under a logical name. */
	public function addText(name:String, text:String):Void
	{
		texts.set(name, text);
		refreshDecodedCache(name);
	}

	/** Registers bitmap data under a logical name. */
	public function addBitmapData(name:String, value:BitmapData):Void
	{
		bitmapData.set(name, value);
	}

	/** Registers raw bytes under a logical name. */
	public function addBytes(name:String, value:Bytes):Void
	{
		bytesData.set(name, value);
		refreshDecodedCache(name);
	}

	/** Registers XML data under a logical name. */
	public function addXml(name:String, value:Xml):Void
	{
		xmlData.set(name, value);
		refreshDecodedCache(name);
	}

	/** Registers decoded JSON data under a logical name. */
	public function addJson(name:String, value:Dynamic):Void
	{
		jsonData.set(name, value);
		refreshDecodedCache(name);
	}

	/** Registers a manifest-backed asset root under a logical name. */
	public function addManifest(name:String, manifest:AssetManifest):Void
	{
		manifests.set(name, manifest);
	}

	/** Registers a texture under a logical name. */
	public function addTexture(name:String, texture:Texture):Void
	{
		textures.set(name, texture);
	}

	/** Registers a texture atlas under a logical name. */
	public function addTextureAtlas(name:String, atlas:TextureAtlas):Void
	{
		atlases.set(name, atlas);
	}

	/** Registers a sound or sound-like object under a logical name. */
	public function addSound(name:String, sound:ISound):Void
	{
		attachSoundEngine(sound);
		sounds.set(name, sound);
	}

	/** Registers a loaded `Sound` under a logical name. */
	public function addLoadedSound(name:String, sound:Sound):Void
	{
		addSound(name, sound);
	}

	/** Registers a tileset under a logical name. */
	public function addTileset(name:String, tileset:Tileset):Void
	{
		tilesets.set(name, tileset);
	}

	/** Registers a texture array family under a logical name. */
	public function addTextureArrayFamily(name:String, family:TextureArrayFamily):Void
	{
		textureArrayFamilies.set(name, family);
	}

	/**
	 * Disposes all cached disposable assets and clears manager state.
	 */
	public function dispose():Void
	{
		disposed = true;
		for (shared in sharedTextures) shared.dispose();
		sharedTextures.clear();
		refreshPackBackend();
		if (catalogValue != null) lastKnownCatalogValue = catalogValue;
		lastCatalogChangeContext = describeCatalogChange("dispose()");
		var disposedObjects:ObjectMap<Dynamic, Bool> = new ObjectMap();

		for (atlas in atlases)
		{
			if (atlas == null || disposedObjects.exists(atlas)) continue;

			disposedObjects.set(atlas, true);
			if (atlas.texture != null) disposedObjects.set(atlas.texture, true);
			atlas.dispose();
		}

		for (texture in textures)
		{
			if (texture == null || disposedObjects.exists(texture)) continue;

			disposedObjects.set(texture, true);
			texture.dispose();
		}

		for (data in bitmapData)
		{
			if (data == null || disposedObjects.exists(data)) continue;

			disposedObjects.set(data, true);
			data.dispose();
		}

		for (tileset in tilesets)
		{
			if (tileset == null || disposedObjects.exists(tileset)) continue;

			disposedObjects.set(tileset, true);
			tileset.dispose();
		}

		for (sound in sounds)
		{
			if (sound == null || disposedObjects.exists(sound)) continue;

			disposedObjects.set(sound, true);
			sound.dispose();
		}

		// Mirror evictResident's BITMAP_FONT disposal: the backing GPU texture is the
		// `@texture` companion stored in the `textures` map. The companion may already
		// have been disposed by the `textures` loop above, so guard against double-free.
		for (bitmapFontName in bitmapFonts.keys())
		{
			if (bitmapFontName == null) continue;
			var bitmapFontTexture = textures.get(bitmapFontName + "@texture");
			if (bitmapFontTexture == null || disposedObjects.exists(bitmapFontTexture)) continue;

			disposedObjects.set(bitmapFontTexture, true);
			bitmapFontTexture.dispose();
		}

		// Mirror evictResident's PARTICLE_EFFECT disposal: the particle texture is the
		// `@texture` companion exposed via `ParticleEffectAsset.texture`. Guard against
		// double-free in case the `textures` loop already disposed it.
		for (particleEffect in particleEffects)
		{
			if (particleEffect == null) continue;
			var particleTexture = particleEffect.texture;
			if (particleTexture == null || disposedObjects.exists(particleTexture)) continue;

			disposedObjects.set(particleTexture, true);
			particleTexture.dispose();
		}

		// Texture array families own grouping/compressed-family state (not the member
		// textures themselves). evictResident has no per-asset path for them, so they
		// previously leaked their native grouping state on full teardown.
		for (textureArrayFamily in textureArrayFamilies)
		{
			if (textureArrayFamily == null || disposedObjects.exists(textureArrayFamily)) continue;

			disposedObjects.set(textureArrayFamily, true);
			textureArrayFamily.dispose();
		}

		atlases = new Map();
		bitmapFonts = new Map();
		bitmapData = new Map();
		bundlePins = new IntMap();
		bytesData = new Map();
		catalogValue = null;
		decodedData = new IntMap();
		fonts = new Map();
		jsonData = new Map();
		manifests = new Map();
		particleEffects = new Map();
		pendingLoads = new IntMap();
		renderContext = null;
		residentPins = new IntMap();
		if (defaultLoadOperation != null) defaultLoadOperation.cancel();
		sounds = new Map();
		texts = new Map();
		textures = new Map();
		textureArrayFamilies = new Map();
		tilesets = new Map();
		xmlData = new Map();
	}

	/** Returns a cached text asset by name. */
	public function getText(name:String):String
	{
		return texts.get(name);
	}

	/** Returns cached text asset names filtered by prefix. */
	public function getTextNames(prefix:String = ""):Array<String>
	{
		return collectNames(texts, prefix);
	}

	/** Returns cached bitmap data by name. */
	public function getBitmapData(name:String):BitmapData
	{
		return bitmapData.get(name);
	}

	/** Returns cached bytes by name. */
	public function getBytes(name:String):Bytes
	{
		return bytesData.get(name);
	}

	/** Returns cached byte asset names filtered by prefix. */
	public function getBytesNames(prefix:String = ""):Array<String>
	{
		return collectNames(bytesData, prefix);
	}

	/** Returns cached XML by name. */
	public function getXml(name:String):Xml
	{
		return xmlData.get(name);
	}

	/** Returns cached XML asset names filtered by prefix. */
	public function getXmlNames(prefix:String = ""):Array<String>
	{
		return collectNames(xmlData, prefix);
	}

	/** Returns cached JSON data by name. */
	public function getJson(name:String):Dynamic
	{
		return jsonData.get(name);
	}

	/** Returns cached JSON asset names filtered by prefix. */
	public function getJsonNames(prefix:String = ""):Array<String>
	{
		return collectNames(jsonData, prefix);
	}

	/** Returns a cached manifest by name. */
	public function getManifest(name:String):AssetManifest
	{
		return manifests.get(name);
	}

	/** Returns cached manifest names filtered by prefix. */
	public function getManifestNames(prefix:String = ""):Array<String>
	{
		return collectNames(manifests, prefix);
	}

	/** Returns cached bitmap-data names filtered by prefix. */
	public function getBitmapDataNames(prefix:String = ""):Array<String>
	{
		return collectNames(bitmapData, prefix);
	}

	/**
	 * Returns a cached texture by name.
	 *
	 * Atlas sub-textures are also resolved when the logical name points at a sub-texture entry.
	 */
	public function getTexture(name:String):Texture
	{
		var direct = textures.get(name);
		if (direct != null)
		{
			keepSharedTextureCached(name);
			return direct;
		}

		var entry = catalogValue != null ? catalogValue.entry(name) : null;
		if (entry != null && entry.kind == AssetKind.SUB_TEXTURE)
		{
			return cast getCachedEntryValue(entry);
		}

		return null;
	}

	/** Returns cached texture names filtered by prefix. */
	public function getTextureNames(prefix:String = ""):Array<String>
	{
		return collectNames(textures, prefix);
	}

	/**
	 * Returns cached textures matching a prefix, or textures from a specific atlas.
	 */
	public function getTextures(prefix:String = "", atlasName:String = null):Array<Texture>
	{
		if (atlasName != null)
		{
			var atlas = atlases.get(atlasName);
			return atlas != null ? atlas.getTextures(prefix) : [];
		}

		var results:Array<Texture> = [];
		for (name in getTextureNames(prefix))
		{
			results.push(textures.get(name));
		}
		return results;
	}

	/** Returns a cached texture atlas by name. */
	public function getTextureAtlas(name:String):TextureAtlas
	{
		return atlases.get(name);
	}

	/** Returns cached texture atlas names filtered by prefix. */
	public function getTextureAtlasNames(prefix:String = ""):Array<String>
	{
		return collectNames(atlases, prefix);
	}

	/** Returns a cached sound-like asset by name. */
	public function getSound(name:String):ISound
	{
		return sounds.get(name);
	}

	/** Returns a cached loaded `Sound` by name when available. */
	public function getLoadedSound(name:String):Sound
	{
		return Std.downcast(sounds.get(name), Sound);
	}

	/** Returns cached sound names filtered by prefix. */
	public function getSoundNames(prefix:String = ""):Array<String>
	{
		return collectNames(sounds, prefix);
	}

	/**
	 * Plays a cached sound by name using the classic channel-style API.
	 */
	public function playSound(name:String, startTime:Float = 0.0, loops:Int = 0, ?transform:SoundTransform):SoundChannel
	{
		var sound = sounds.get(name);
		return sound != null ? sound.play(startTime, loops, transform) : null;
	}

	/**
	 * Plays a cached loaded sound by name using `PlaybackOptions`.
	 */
	public function playSoundInstance(name:String, ?options:PlaybackOptions):AudioVoice
	{
		var sound = getLoadedSound(name);
		return sound != null ? sound.playWith(options) : null;
	}

	/** Returns a cached tileset by name. */
	public function getTileset(name:String):Tileset
	{
		return tilesets.get(name);
	}

	/** Returns cached tileset names filtered by prefix. */
	public function getTilesetNames(prefix:String = ""):Array<String>
	{
		return collectNames(tilesets, prefix);
	}

	/** Returns a cached texture array family by name. */
	public function getTextureArrayFamily(name:String):TextureArrayFamily
	{
		return textureArrayFamilies.get(name);
	}

	/** Removes cached text by name. */
	public function removeText(name:String, dispose:Bool = false):Void
	{
		texts.remove(name);
		removeDecodedCache(name);
	}

	/** Removes cached bitmap data and optionally disposes it. */
	public function removeBitmapData(name:String, dispose:Bool = false):Void
	{
		var value = bitmapData.get(name);
		bitmapData.remove(name);
		if (dispose && value != null) value.dispose();
	}

	/** Removes cached bytes by name. */
	public function removeBytes(name:String):Void
	{
		bytesData.remove(name);
		removeDecodedCache(name);
	}

	/** Removes cached XML by name. */
	public function removeXml(name:String):Void
	{
		xmlData.remove(name);
		removeDecodedCache(name);
	}

	/** Removes cached JSON by name. */
	public function removeJson(name:String):Void
	{
		jsonData.remove(name);
		removeDecodedCache(name);
	}

	/** Removes a cached texture and optionally disposes it. */
	public function removeTexture(name:String, dispose:Bool = false):Void
	{
		var value = textures.get(name);
		textures.remove(name);
		if (dispose && value != null) value.dispose();
	}

	/** Removes a cached texture atlas and optionally disposes it. */
	public function removeTextureAtlas(name:String, dispose:Bool = false):Void
	{
		var value = atlases.get(name);
		atlases.remove(name);
		if (dispose && value != null) value.dispose();
	}

	/** Removes a cached sound by name. */
	public function removeSound(name:String):Void
	{
		sounds.remove(name);
	}

	/** Removes a cached tileset and optionally disposes it. */
	public function removeTileset(name:String, dispose:Bool = false):Void
	{
		var value = tilesets.get(name);
		tilesets.remove(name);
		if (dispose && value != null) value.dispose();
	}

	/**
	 * Returns an existing texture array family or creates one on demand.
	 *
	 * This is useful when textures already exist and you want to opt them into array batching
	 * explicitly, for example before building one or more `Animation` instances from same-sized
	 * frame textures.
	 */
	public function getOrCreateTextureArrayFamily(name:String):TextureArrayFamily
	{
		var family = textureArrayFamilies.get(name);
		if (family == null)
		{
			family = new TextureArrayFamily(name);
			textureArrayFamilies.set(name, family);
		}

		return family;
	}

	/**
	 * Loads and caches a text asset.
	 *
	 * @throws AssetError If no asset backend has been configured.
	 */
	public function loadText(name:String, path:String, onComplete:String->Void, ?onError:Dynamic->Void):Void
	{
		if (backend == null) throw new AssetError("Asset backend not configured.");
		backend.loadText(path, function(text)
		{
			texts.set(name, text);
			refreshDecodedCache(name);
			if (onComplete != null) onComplete(text);
		}, onError != null ? onError : function(_:Dynamic) {});
	}

	/**
	 * Loads and caches a bytes asset.
	 *
	 * @throws AssetError If no asset backend has been configured.
	 */
	public function loadBytes(name:String, path:String, onComplete:Bytes->Void, ?onError:Dynamic->Void):Void
	{
		if (backend == null) throw new AssetError("Asset backend not configured.");
		backend.loadBytes(path, function(bytes)
		{
			bytesData.set(name, bytes);
			refreshDecodedCache(name);
			if (onComplete != null) onComplete(bytes);
		}, onError != null ? onError : function(_:Dynamic) {});
	}

	/**
	 * Opens an independent encoded source without populating the byte cache. Caller owns close().
	 * Uses an optional backend capability; legacy/browser backends explicitly report a whole-byte
	 * fallback through source.streaming == false. Paths resolve at the same boundary as loadBytes.
	 */
	public function openByteSource(path:String, onComplete:IAssetByteSource->Void, onError:Dynamic->Void):Void
	{
		if (backend == null || disposed) throw new AssetError("Asset backend is unavailable.");
		var complete = function(source:IAssetByteSource)
		{
			if (disposed) { source.close(); onError(new AssetError("Asset manager was disposed while opening source.")); return; }
			onComplete(source);
		};
		if (Std.isOfType(backend, IAssetByteSourceBackend))
		{
			(cast backend:IAssetByteSourceBackend).openByteSource(path, complete, onError);
			return;
		}
		backend.loadBytes(path, function(bytes) complete(new BytesAssetSource(bytes)), onError);
	}

	/**
	 * Loads, parses, and caches an XML asset.
	 *
	 * @throws AssetError If no asset backend has been configured.
	 */
	public function loadXml(name:String, path:String, onComplete:Xml->Void, ?onError:Dynamic->Void):Void
	{
		if (backend == null) throw new AssetError("Asset backend not configured.");
		backend.loadText(path, function(text)
		{
			try
			{
				var xml = Xml.parse(text);
				xmlData.set(name, xml);
				refreshDecodedCache(name);
				if (onComplete != null) onComplete(xml);
			}
			catch (error:Dynamic)
			{
				(onError != null ? onError : function(_:Dynamic) {})(error);
			}
		}, onError != null ? onError : function(_:Dynamic) {});
	}

	/**
	 * Loads, parses, and caches a JSON asset.
	 *
	 * @throws AssetError If no asset backend has been configured.
	 */
	public function loadJson(name:String, path:String, onComplete:Dynamic->Void, ?onError:Dynamic->Void):Void
	{
		if (backend == null) throw new AssetError("Asset backend not configured.");
		backend.loadText(path, function(text)
		{
			try
			{
				var json = Json.parse(text);
				jsonData.set(name, json);
				refreshDecodedCache(name);
				if (onComplete != null) onComplete(json);
			}
			catch (error:Dynamic)
			{
				(onError != null ? onError : function(_:Dynamic) {})(error);
			}
		}, onError != null ? onError : function(_:Dynamic) {});
	}

	/**
	 * Loads, parses, and caches a manifest-backed asset root.
	 *
	 * @throws AssetError If no asset backend has been configured.
	 */
	public function loadManifest(name:String, path:String, onComplete:AssetManifest->Void, ?onError:Dynamic->Void):Void
	{
		if (backend == null) throw new AssetError("Asset backend not configured.");
		backend.loadText(path, function(text)
		{
			try
			{
				var manifest = AssetManifest.parse(text);
				manifests.set(name, manifest);
				if (onComplete != null) onComplete(manifest);
			}
			catch (error:Dynamic)
			{
				(onError != null ? onError : function(_:Dynamic) {})(error);
			}
		}, onError != null ? onError : function(_:Dynamic) {});
	}

	/**
	 * Loads and caches bitmap data.
	 *
	 * @throws AssetError If no asset backend has been configured.
	 */
	public function loadBitmapData(name:String, path:String, onComplete:BitmapData->Void, ?onError:Dynamic->Void):Void
	{
		if (backend == null) throw new AssetError("Asset backend not configured.");
		backend.loadBitmapData(path, function(data)
		{
			if (data == null)
			{
				(onError != null ? onError : function(_:Dynamic) {})(new AssetError("Bitmap data load completed with null for `" + path + "`."));
				return;
			}
			bitmapData.set(name, data);
			if (onComplete != null) onComplete(data);
		}, onError != null ? onError : function(_:Dynamic) {});
	}

	/**
	 * Loads and caches a texture.
	 *
	 * Packed texture variants are handled automatically and the loaded texture can optionally
	 * be inserted into a texture array family.
	 *
	 * Use `arrayFamilyName` when you want compatible standalone textures, such as animation
	 * frames or character pages, to join the same array family as they load.
	 *
	 * @param name Cache key used to store the loaded texture.
	 * @param path Runtime asset path or source path for the texture.
	 * @param onComplete Called with the loaded texture.
	 * @param onError Optional error callback.
	 * @param arrayFamilyName Optional shared family name for texture-array batching.
	 * @param arrayLayer Optional explicit family layer, or `-1` to append automatically.
	 * @throws AssetError If no asset backend has been configured.
	 */
	public function loadTexture(name:String, path:String, onComplete:Texture->Void, ?onError:Dynamic->Void, ?arrayFamilyName:String, arrayLayer:Int = -1):Void
	{
		if (backend == null) throw new AssetError("Asset backend not configured.");
		if (isCompressedTexturePath(path))
		{
			loadCompressedTexture(name, path, function(texture)
			{
				if (texture == null)
				{
					(onError != null ? onError : function(_:Dynamic) {})(new AssetError("Compressed texture load completed with null for `" + path + "`."));
					return;
				}
				if (texture != null && arrayFamilyName != null)
				{
					getOrCreateTextureArrayFamily(arrayFamilyName).addTexture(texture, arrayLayer);
				}
				textures.set(name, texture);
				if (onComplete != null) onComplete(texture);
			}, onError != null ? onError : function(_:Dynamic) {});
			return;
		}

		backend.loadTexture(path, function(texture)
		{
			if (texture == null)
			{
				(onError != null ? onError : function(_:Dynamic) {})(new AssetError("Texture load completed with null for `" + path + "`."));
				return;
			}
			if (texture != null && arrayFamilyName != null)
			{
				getOrCreateTextureArrayFamily(arrayFamilyName).addTexture(texture, arrayLayer);
			}
			textures.set(name, texture);
			if (onComplete != null) onComplete(texture);
		}, onError != null ? onError : function(_:Dynamic) {});
	}

	/**
	 * Loads a texture and slices it into a grid-backed tileset.
	 */
	public function loadGridTileset(name:String, path:String, tileWidth:Int, tileHeight:Int, onComplete:Tileset->Void, ?onError:Dynamic->Void,
			margin:Int = 0, spacing:Int = 0, ?arrayFamilyName:String, arrayLayer:Int = -1):Void
	{
		loadTexture(name + "@texture", path, function(texture)
		{
			var tileset = Tileset.fromTextureGrid(texture, tileWidth, tileHeight, margin, spacing);
			tilesets.set(name, tileset);
			if (onComplete != null) onComplete(tileset);
		}, onError, arrayFamilyName, arrayLayer);
	}

	/**
	 * Loads and caches a streaming or backend-native sound.
	 *
	 * @throws AssetError If no asset backend has been configured.
	 */
	public function loadSound(name:String, path:String, onComplete:ISound->Void, ?onError:Dynamic->Void):Void
	{
		if (backend == null) throw new AssetError("Asset backend not configured.");
		backend.loadSound(path, function(sound)
		{
			attachSoundEngine(sound);
			sounds.set(name, sound);
			if (onComplete != null) onComplete(sound);
		}, onError != null ? onError : function(_:Dynamic) {});
	}

	/**
	 * Loads a sound for streamed playback (see `AudioEngine.stream`) and caches it as `name`, or does not cache it when
	 * `name` is `null`.
	 */
	public function streamSound(name:Null<String>, path:String, onComplete:Sound->Void, ?onError:Dynamic->Void):Void
	{
		var resolvedEngine = audioEngine != null ? audioEngine : AudioEngine.shared;
		resolvedEngine.stream(path, function(sound)
		{
			if (name != null) sounds.set(name, sound);
			if (onComplete != null) onComplete(sound);
		}, onError != null ? onError : function(_:Dynamic) {});
	}

	/**
	 * Loads and caches a fully loaded `Sound` instance.
	 */
	public function loadLoadedSound(name:String, path:String, onComplete:Sound->Void, ?onError:Dynamic->Void):Void
	{
		var resolvedEngine = audioEngine != null ? audioEngine : AudioEngine.shared;
		Sound.load(path, function(sound)
		{
			attachSoundEngine(sound);
			sounds.set(name, sound);
			if (onComplete != null) onComplete(sound);
		}, onError, resolvedEngine);
	}

	/**
	 * Loads and caches a texture atlas from texture and XML companions.
	 *
	 * @throws AssetError If no asset backend has been configured.
	 */
	public function loadTextureAtlas(name:String, texturePath:String, xmlPath:String, onComplete:TextureAtlas->Void, ?onError:Dynamic->Void, ?arrayFamilyName:String,
			arrayLayer:Int = -1):Void
	{
		if (backend == null) throw new AssetError("Asset backend not configured.");

		var pendingTexture:Texture = null;
		var pendingXml:String = null;
		var fail = onError != null ? onError : function(_:Dynamic) {};

		var maybeComplete = function()
		{
			if (pendingTexture == null || pendingXml == null) return;

			var atlas = TextureAtlas.fromXml(pendingTexture, pendingXml);
			atlases.set(name, atlas);
			if (onComplete != null) onComplete(atlas);
		};

		#if (js && html5)
		loadTexture(name + "@texture", texturePath, function(texture)
		{
			pendingTexture = texture;
			maybeComplete();
		}, fail, arrayFamilyName, arrayLayer);

		loadText(name + "@xml", xmlPath, function(text)
		{
			pendingXml = text;
			maybeComplete();
		}, fail);
		#else
		loadText(name + "@xml", xmlPath, function(text)
		{
			pendingXml = text;
			loadTexture(name + "@texture", texturePath, function(texture)
			{
				pendingTexture = texture;
				maybeComplete();
			}, fail, arrayFamilyName, arrayLayer);
		}, fail);
		#end
	}

	/** Queues a text asset on the default load operation. */
	public function enqueueText(name:String, path:String):Void
	{
		defaultLoadOperation.enqueueText(name, path);
	}

	/** Queues a bytes asset on the default load operation. */
	public function enqueueBytes(name:String, path:String):Void
	{
		defaultLoadOperation.enqueueBytes(name, path);
	}

	/** Queues an XML asset on the default load operation. */
	public function enqueueXml(name:String, path:String):Void
	{
		defaultLoadOperation.enqueueXml(name, path);
	}

	/** Queues a JSON asset on the default load operation. */
	public function enqueueJson(name:String, path:String):Void
	{
		defaultLoadOperation.enqueueJson(name, path);
	}

	/** Queues bitmap data on the default load operation. */
	public function enqueueBitmapData(name:String, path:String):Void
	{
		defaultLoadOperation.enqueueBitmapData(name, path);
	}

	/**
	 * Queues a texture on the default load operation.
	 *
	 * Use `arrayFamilyName` to place compatible textures into the same texture-array family
	 * as they load.
	 */
	public function enqueueTexture(name:String, path:String, ?arrayFamilyName:String, arrayLayer:Int = -1):Void
	{
		defaultLoadOperation.enqueueTexture(name, path, arrayFamilyName, arrayLayer);
	}

	/** Queues a grid tileset on the default load operation. */
	public function enqueueGridTileset(name:String, path:String, tileWidth:Int, tileHeight:Int, margin:Int = 0, spacing:Int = 0, ?arrayFamilyName:String,
			arrayLayer:Int = -1):Void
	{
		defaultLoadOperation.enqueueGridTileset(name, path, tileWidth, tileHeight, margin, spacing, arrayFamilyName, arrayLayer);
	}

	/** Queues a sound on the default load operation. */
	public function enqueueSound(name:String, path:String):Void
	{
		defaultLoadOperation.enqueueSound(name, path);
	}

	/** Queues a fully loaded `Sound` on the default load operation. */
	public function enqueueLoadedSound(name:String, path:String):Void
	{
		defaultLoadOperation.enqueueLoadedSound(name, path);
	}

	/** Queues a texture atlas on the default load operation. */
	public function enqueueTextureAtlas(name:String, texturePath:String, xmlPath:String, ?arrayFamilyName:String, arrayLayer:Int = -1):Void
	{
		defaultLoadOperation.enqueueTextureAtlas(name, texturePath, xmlPath, arrayFamilyName, arrayLayer);
	}

	/** Creates an independent load operation bound to this manager. */
	public function createLoadOperation():AssetLoadOperation
	{
		return new AssetLoadOperation(this);
	}

	/** Cancels and clears the default queued load operation. */
	public function cancelQueue():Void
	{
		defaultLoadOperation.cancel();
	}

	/**
	 * Starts the default queued load operation.
	 *
	 * @param onProgress Progress callback receiving completed count, total count, and ratio.
	 * @param onComplete Optional completion callback.
	 * @param onError Optional error callback.
	 * @param concurrency Maximum number of queued loads to process at once.
	 */
	public function loadQueue(onProgress:Int->Int->Float->Void, ?onComplete:Void->Void, ?onError:Dynamic->Void, concurrency:Int = 1):Void
	{
		defaultLoadOperation.load(onProgress, onComplete, onError, concurrency);
	}

	private function executeTypedLoad(entry:AssetCatalogEntry, policy:AssetLoadPolicy, onComplete:Dynamic->Void, onError:Dynamic->Void):Void
	{
		var resident = getResidentEntry(entry);
		if (resident == null)
		{
			if (onComplete != null) onComplete(null);
			return;
		}

		switch (resident.kind)
		{
			case AssetKind.TEXT:
				if (policy == AssetLoadPolicy.BYPASS_CACHE)
				{
					if (backend == null) throw new AssetError("Asset backend not configured.");
					backend.loadText(resident.runtimePath, function(value) onComplete(resolveLoadedValue(entry, value)), onError);
				}
				else loadText(resident.logicalPath, resident.runtimePath, function(_) onComplete(getCachedEntryValue(entry)), onError);
			case AssetKind.BYTES:
				if (policy == AssetLoadPolicy.BYPASS_CACHE)
				{
					if (backend == null) throw new AssetError("Asset backend not configured.");
					backend.loadBytes(resident.runtimePath, function(value) onComplete(resolveLoadedValue(entry, value)), onError);
				}
				else loadBytes(resident.logicalPath, resident.runtimePath, function(_) onComplete(getCachedEntryValue(entry)), onError);
			case AssetKind.XML:
				if (policy == AssetLoadPolicy.BYPASS_CACHE)
				{
					if (backend == null) throw new AssetError("Asset backend not configured.");
					backend.loadText(resident.runtimePath, function(text)
					{
						try onComplete(resolveLoadedValue(entry, Xml.parse(text))) catch (error:Dynamic) onError(error);
					}, onError);
				}
				else loadXml(resident.logicalPath, resident.runtimePath, function(_) onComplete(getCachedEntryValue(entry)), onError);
			case AssetKind.JSON:
				if (policy == AssetLoadPolicy.BYPASS_CACHE)
				{
					if (backend == null) throw new AssetError("Asset backend not configured.");
					backend.loadText(resident.runtimePath, function(text)
					{
						try onComplete(resolveLoadedValue(entry, Json.parse(text))) catch (error:Dynamic) onError(error);
					}, onError);
				}
				else loadJson(resident.logicalPath, resident.runtimePath, function(_) onComplete(getCachedEntryValue(entry)), onError);
			case AssetKind.MANIFEST:
				var manifestPath = resident.manifestPath != null && resident.manifestPath.length > 0 ? resident.manifestPath : resident.runtimePath;
				if (policy == AssetLoadPolicy.BYPASS_CACHE)
				{
					if (backend == null) throw new AssetError("Asset backend not configured.");
					backend.loadText(manifestPath, function(text)
					{
						try onComplete(resolveLoadedValue(entry, AssetManifest.parse(text))) catch (error:Dynamic) onError(error);
					}, onError);
				}
				else loadManifest(resident.logicalPath, manifestPath, function(_) onComplete(getCachedEntryValue(entry)), onError);
			case AssetKind.BITMAP_DATA:
				if (policy == AssetLoadPolicy.BYPASS_CACHE)
				{
					if (backend == null) throw new AssetError("Asset backend not configured.");
					backend.loadBitmapData(resident.runtimePath, function(value) onComplete(resolveLoadedValue(entry, value)), onError);
				}
				else loadBitmapData(resident.logicalPath, resident.runtimePath, function(_) onComplete(getCachedEntryValue(entry)), onError);
			case AssetKind.FONT:
				loadFontEntry(resident, policy, function(value) onComplete(resolveLoadedValue(entry, value)), onError);
			case AssetKind.BITMAP_FONT:
				loadBitmapFontEntry(entry, resident, policy, function(value) onComplete(resolveLoadedValue(entry, value)), onError);
			case AssetKind.PARTICLE_EFFECT:
				loadParticleEffectEntry(resident, policy, function(value) onComplete(resolveLoadedValue(entry, value)), onError);
			case AssetKind.TEXTURE:
				loadTextureEntry(entry, resident, policy, function(value) onComplete(resolveLoadedValue(entry, value)), onError);
			case AssetKind.SOUND:
				if (entry.cacheHint == AssetCacheHint.STREAM || resident.cacheHint == AssetCacheHint.STREAM)
				{
					streamSound(policy == AssetLoadPolicy.BYPASS_CACHE ? null : resident.logicalPath, resident.runtimePath,
						function(value) onComplete(policy == AssetLoadPolicy.BYPASS_CACHE ? resolveLoadedValue(entry, value) : getCachedEntryValue(entry)), onError);
				}
				else if (policy == AssetLoadPolicy.BYPASS_CACHE)
				{
					if (backend == null) throw new AssetError("Asset backend not configured.");
					backend.loadSound(resident.runtimePath, function(value)
					{
						attachSoundEngine(value);
						onComplete(resolveLoadedValue(entry, value));
					}, onError);
				}
				else loadSound(resident.logicalPath, resident.runtimePath, function(_) onComplete(getCachedEntryValue(entry)), onError);
			case AssetKind.ATLAS, AssetKind.SUB_TEXTURE:
				loadTextureAtlasEntry(entry, resident, policy, function(value) onComplete(resolveLoadedValue(entry, value)), onError);
		}
	}

	private function loadTextureEntry(entry:AssetCatalogEntry, resident:AssetCatalogEntry, policy:AssetLoadPolicy, onComplete:Texture->Void, onError:Dynamic->Void):Void
	{
		var candidates = collectTextureCandidates(resident, resident.runtimePath);
		if (policy == AssetLoadPolicy.BYPASS_CACHE)
		{
			loadTextureCandidatesBypass(candidates, onComplete, onError);
		}
		else
		{
			loadTextureCandidatesCached(resident.logicalPath, candidates, onComplete, onError);
		}
	}

	private function loadFontEntry(entry:AssetCatalogEntry, policy:AssetLoadPolicy, onComplete:Font->Void, onError:Dynamic->Void):Void
	{
		try
		{
			var font = Font.fromAssetId(entry != null ? entry.runtimePath : null);
			if (font == null)
			{
				throw new AssetError("Could not resolve embedded font `" + (entry != null ? entry.runtimePath : "null") + "`.");
			}

			if (policy != AssetLoadPolicy.BYPASS_CACHE)
			{
				fonts.set(entry.logicalPath, font);
			}
			if (onComplete != null) onComplete(font);
		}
		catch (error:Dynamic)
		{
			(onError != null ? onError : function(_:Dynamic) {})(error);
		}
	}

	private function loadBitmapFontEntry(entry:AssetCatalogEntry, resident:AssetCatalogEntry, policy:AssetLoadPolicy, onComplete:BitmapFont->Void,
			onError:Dynamic->Void):Void
	{
		var candidates = collectTextureCandidates(resident, resident.texturePath);
		if (policy == AssetLoadPolicy.BYPASS_CACHE)
		{
			loadBitmapFontBypass(resident, candidates, onComplete, onError);
		}
		else
		{
			loadBitmapFontCached(resident, candidates, onComplete, onError);
		}
	}

	private function loadParticleEffectEntry(entry:AssetCatalogEntry, policy:AssetLoadPolicy, onComplete:ParticleEffectAsset->Void, onError:Dynamic->Void):Void
	{
		var candidates = collectTextureCandidates(entry, entry.texturePath);
		if (policy == AssetLoadPolicy.BYPASS_CACHE)
		{
			loadParticleEffectBypass(entry, candidates, onComplete, onError);
		}
		else
		{
			loadParticleEffectCached(entry, candidates, onComplete, onError);
		}
	}

	private function loadTextureAtlasEntry(entry:AssetCatalogEntry, resident:AssetCatalogEntry, policy:AssetLoadPolicy, onComplete:TextureAtlas->Void,
			onError:Dynamic->Void):Void
	{
		var candidates = collectTextureCandidates(resident, resident.texturePath);
		if (policy == AssetLoadPolicy.BYPASS_CACHE)
		{
			loadTextureAtlasBypass(resident, candidates, onComplete, onError);
		}
		else
		{
			loadTextureAtlasCached(resident, candidates, onComplete, onError);
		}
	}

	private function loadBitmapFontCached(entry:AssetCatalogEntry, candidates:Array<PackedTextureVariant>, onComplete:BitmapFont->Void, onError:Dynamic->Void):Void
	{
		if (backend == null) throw new AssetError("Asset backend not configured.");
		var pendingTexture:Texture = null;
		var pendingXml:String = null;
		var fail = onError != null ? onError : function(_:Dynamic) {};
		var maybeComplete = function()
		{
			if (pendingTexture == null || pendingXml == null) return;
			try
			{
				var bitmapFont = new BitmapFont(pendingTexture, pendingXml);
				bitmapFonts.set(entry.logicalPath, bitmapFont);
				if (onComplete != null) onComplete(bitmapFont);
			}
			catch (error:Dynamic)
			{
				fail(error);
			}
		};

		#if (js && html5)
		loadTextureCandidatesCached(entry.logicalPath + "@texture", candidates, function(texture)
		{
			pendingTexture = texture;
			maybeComplete();
		}, fail);

		loadText(entry.logicalPath + "@xml", entry.xmlPath, function(text)
		{
			pendingXml = text;
			maybeComplete();
		}, fail);
		#else
		loadText(entry.logicalPath + "@xml", entry.xmlPath, function(text)
		{
			pendingXml = text;
			loadTextureCandidatesCached(entry.logicalPath + "@texture", candidates, function(texture)
			{
				pendingTexture = texture;
				maybeComplete();
			}, fail);
		}, fail);
		#end
	}

	private function loadBitmapFontBypass(entry:AssetCatalogEntry, candidates:Array<PackedTextureVariant>, onComplete:BitmapFont->Void, onError:Dynamic->Void):Void
	{
		if (backend == null) throw new AssetError("Asset backend not configured.");
		var pendingTexture:Texture = null;
		var pendingXml:String = null;
		var fail = onError != null ? onError : function(_:Dynamic) {};
		var maybeComplete = function()
		{
			if (pendingTexture == null || pendingXml == null) return;
			try
			{
				if (onComplete != null) onComplete(new BitmapFont(pendingTexture, pendingXml));
			}
			catch (error:Dynamic)
			{
				fail(error);
			}
		};

		#if (js && html5)
		loadTextureCandidatesBypass(candidates, function(texture)
		{
			pendingTexture = texture;
			maybeComplete();
		}, fail);

		backend.loadText(entry.xmlPath, function(text)
		{
			pendingXml = text;
			maybeComplete();
		}, fail);
		#else
		backend.loadText(entry.xmlPath, function(text)
		{
			pendingXml = text;
			loadTextureCandidatesBypass(candidates, function(texture)
			{
				pendingTexture = texture;
				maybeComplete();
			}, fail);
		}, fail);
		#end
	}

	private function loadParticleEffectCached(entry:AssetCatalogEntry, candidates:Array<PackedTextureVariant>, onComplete:ParticleEffectAsset->Void, onError:Dynamic->Void):Void
	{
		if (backend == null) throw new AssetError("Asset backend not configured.");
		var pendingTexture:Texture = null;
		var pendingXml:Xml = null;
		var fail = onError != null ? onError : function(_:Dynamic) {};
		var maybeComplete = function()
		{
			if (pendingTexture == null || pendingXml == null) return;
			var effect = new ParticleEffectAsset(pendingXml, pendingTexture);
			particleEffects.set(entry.logicalPath, effect);
			if (onComplete != null) onComplete(effect);
		};

		#if (js && html5)
		loadTextureCandidatesCached(entry.logicalPath + "@texture", candidates, function(texture)
		{
			pendingTexture = texture;
			maybeComplete();
		}, fail);

		loadXml(entry.logicalPath + "@xml", entry.xmlPath, function(xml)
		{
			pendingXml = xml;
			maybeComplete();
		}, fail);
		#else
		loadXml(entry.logicalPath + "@xml", entry.xmlPath, function(xml)
		{
			pendingXml = xml;
			loadTextureCandidatesCached(entry.logicalPath + "@texture", candidates, function(texture)
			{
				pendingTexture = texture;
				maybeComplete();
			}, fail);
		}, fail);
		#end
	}

	private function loadParticleEffectBypass(entry:AssetCatalogEntry, candidates:Array<PackedTextureVariant>, onComplete:ParticleEffectAsset->Void, onError:Dynamic->Void):Void
	{
		if (backend == null) throw new AssetError("Asset backend not configured.");
		var pendingTexture:Texture = null;
		var pendingXml:Xml = null;
		var fail = onError != null ? onError : function(_:Dynamic) {};
		var maybeComplete = function()
		{
			if (pendingTexture == null || pendingXml == null) return;
			if (onComplete != null) onComplete(new ParticleEffectAsset(pendingXml, pendingTexture));
		};

		#if (js && html5)
		loadTextureCandidatesBypass(candidates, function(texture)
		{
			pendingTexture = texture;
			maybeComplete();
		}, fail);

		backend.loadText(entry.xmlPath, function(text)
		{
			try
			{
				pendingXml = Xml.parse(text);
				maybeComplete();
			}
			catch (error:Dynamic)
			{
				fail(error);
			}
		}, fail);
		#else
		backend.loadText(entry.xmlPath, function(text)
		{
			try
			{
				pendingXml = Xml.parse(text);
				loadTextureCandidatesBypass(candidates, function(texture)
				{
					pendingTexture = texture;
					maybeComplete();
				}, fail);
			}
			catch (error:Dynamic)
			{
				fail(error);
			}
		}, fail);
		#end
	}

	private function loadTextureAtlasCached(entry:AssetCatalogEntry, candidates:Array<PackedTextureVariant>, onComplete:TextureAtlas->Void, onError:Dynamic->Void):Void
	{
		if (backend == null) throw new AssetError("Asset backend not configured.");
		var pendingTexture:Texture = null;
		var pendingXml:String = null;
		var fail = onError != null ? onError : function(_:Dynamic) {};
		var maybeComplete = function()
		{
			if (pendingTexture == null || pendingXml == null) return;
			var atlas = TextureAtlas.fromXml(pendingTexture, pendingXml);
			atlases.set(entry.logicalPath, atlas);
			if (onComplete != null) onComplete(atlas);
		};

		#if (js && html5)
		loadTextureCandidatesCached(entry.logicalPath + "@texture", candidates, function(texture)
		{
			pendingTexture = texture;
			maybeComplete();
		}, fail);

		loadText(entry.logicalPath + "@xml", entry.xmlPath, function(text)
		{
			pendingXml = text;
			maybeComplete();
		}, fail);
		#else
		loadText(entry.logicalPath + "@xml", entry.xmlPath, function(text)
		{
			pendingXml = text;
			loadTextureCandidatesCached(entry.logicalPath + "@texture", candidates, function(texture)
			{
				pendingTexture = texture;
				maybeComplete();
			}, fail);
		}, fail);
		#end
	}

	private function loadTextureAtlasBypass(entry:AssetCatalogEntry, candidates:Array<PackedTextureVariant>, onComplete:TextureAtlas->Void, onError:Dynamic->Void):Void
	{
		if (backend == null) throw new AssetError("Asset backend not configured.");
		var pendingTexture:Texture = null;
		var pendingXml:String = null;
		var maybeComplete = function()
		{
			if (pendingTexture == null || pendingXml == null) return;
			onComplete(TextureAtlas.fromXml(pendingTexture, pendingXml));
		};

		#if (js && html5)
		loadTextureCandidatesBypass(candidates, function(texture)
		{
			pendingTexture = texture;
			maybeComplete();
		}, onError);

		backend.loadText(entry.xmlPath, function(text)
		{
			pendingXml = text;
			maybeComplete();
		}, onError);
		#else
		backend.loadText(entry.xmlPath, function(text)
		{
			pendingXml = text;
			loadTextureCandidatesBypass(candidates, function(texture)
			{
				pendingTexture = texture;
				maybeComplete();
			}, onError);
		}, onError);
		#end
	}

	private function loadTextureCandidatesCached(name:String, candidates:Array<PackedTextureVariant>, onComplete:Texture->Void, onError:Dynamic->Void):Void
	{
		loadTextureCandidates(name, candidates, false, onComplete, onError);
	}

	private function loadTextureCandidatesBypass(candidates:Array<PackedTextureVariant>, onComplete:Texture->Void, onError:Dynamic->Void):Void
	{
		loadTextureCandidates(null, candidates, true, onComplete, onError);
	}

	private function loadTextureCandidates(name:String, candidates:Array<PackedTextureVariant>, bypassCache:Bool, onComplete:Texture->Void, onError:Dynamic->Void):Void
	{
		var resolvedCandidates = candidates != null ? candidates : [];
		if (resolvedCandidates.length == 0)
		{
			if (onComplete != null) onComplete(null);
			return;
		}

		var fail = onError != null ? onError : function(_:Dynamic) {};
		var tryIndex:Int->Void = null;
		tryIndex = function(index:Int)
		{
			if (index < 0 || index >= resolvedCandidates.length)
			{
				fail(new AssetError("Could not load any texture variant"
					+ (name != null ? " for `" + name + "`" : "")
					+ ". Candidates tried: " + describeTextureCandidates(resolvedCandidates)));
				return;
			}

			var candidate = resolvedCandidates[index];
			var handleError = function(error:Dynamic)
			{
				if (index + 1 < resolvedCandidates.length) tryIndex(index + 1);
				else fail(error);
			};

			if (bypassCache)
			{
				loadTextureUncached(candidate.path, onComplete, handleError);
			}
			else
			{
				loadTexture(name, candidate.path, onComplete, handleError);
			}
		};

		tryIndex(0);
	}

	private function describeTextureCandidates(candidates:Array<PackedTextureVariant>):String
	{
		if (candidates == null || candidates.length == 0) return "none";
		var labels:Array<String> = [];
		for (candidate in candidates)
		{
			if (candidate == null)
			{
				labels.push("null");
				continue;
			}
			labels.push(Std.string(candidate.family) + ":" + candidate.path);
		}
		return labels.join(", ");
	}

	private function loadTextureUncached(path:String, onComplete:Texture->Void, onError:Dynamic->Void):Void
	{
		if (backend == null) throw new AssetError("Asset backend not configured.");
		if (isCompressedTexturePath(path))
		{
			loadCompressedTexture(null, path, onComplete, onError);
			return;
		}

		backend.loadTexture(path, onComplete, onError);
	}

	private function loadCompressedTexture(name:String, path:String, onComplete:Texture->Void, onError:Dynamic->Void):Void
	{
		if (backend == null) throw new AssetError("Asset backend not configured.");
		if (haxe.io.Path.extension(path).toLowerCase() == "ktx2")
		{
			openByteSource(path, function(source)
			{
				var texture:Texture;
				try { texture = Texture.fromKtx2Reader(new gx.textures.Ktx2Reader(source)); }
				catch (error:Dynamic) { source.close(); if (onError != null) onError(error); return; }
				source.close();
				#if sys
				// As DDS: the blocks go once uploaded, and a new render context reads (and inflates) the file again
				if (releaseCompressedTextureBytes) keepCompressedBytesOnFile(texture, path);
				#end
				if (name != null) textures.set(name, texture);
				if (onComplete != null) onComplete(texture);
			}, onError != null ? onError : function(_:Dynamic) {});
			return;
		}
		#if sys
		if (haxe.io.Path.extension(path).toLowerCase() == "dds")
		{
			// Header first, then each level read into its own buffer: the file is never in memory whole beside them
			openByteSource(path, function(source)
			{
				var texture:Texture;
				var deferred = deferCompressedTextureBytes && releaseCompressedTextureBytes;
				try
				{
					texture = Texture.fromCompressedData(deferred ? gx.textures.CompressedTextureParser.parseDdsHeader(source, path)
						: gx.textures.CompressedTextureParser.parseDdsSource(source, path));
				}
				catch (error:Dynamic) { source.close(); if (onError != null) onError(error); return; }
				source.close();
				if (releaseCompressedTextureBytes) keepCompressedBytesOnFile(texture, path);
				if (name != null) textures.set(name, texture);
				if (onComplete != null) onComplete(texture);
			}, onError != null ? onError : function(_:Dynamic) {});
			return;
		}
		#end
		backend.loadBytes(path, function(bytes)
		{
			try
			{
				var texture = Texture.fromCompressedBytes(bytes, path);
				#if sys
				if (releaseCompressedTextureBytes) keepCompressedBytesOnFile(texture, path);
				#end
				if (name != null) textures.set(name, texture);
				if (onComplete != null) onComplete(texture);
			}
			catch (error:Dynamic)
			{
				(onError != null ? onError : function(_:Dynamic) {})(error);
			}
		}, onError != null ? onError : function(_:Dynamic) {});
	}

	#if sys
	/** Lets the texture's encoded bytes go once uploaded, read again from `path` when a render context needs them. */
	@:allow(gx.textures.TextureStream)
	private function keepCompressedBytesOnFile(texture:Texture, path:String):Void
	{
		var payload = texture != null && texture.data != null ? texture.data.compressed : null;
		if (payload == null) return;
		var source = backend;
		var routedThroughPacks = packBackend != null;
		var dds = haxe.io.Path.extension(path).toLowerCase() == "dds";
		payload.setReloader(function()
		{
			// the native backend reads files synchronously, as a reloader must
			if (dds)
			{
				// Level by level, as the first load reads it
				var parsed:gx.textures.CompressedTextureData = null;
				openByteSource(path, function(input)
				{
					try { parsed = gx.textures.CompressedTextureParser.parseDdsSource(input, path); } catch (_:Dynamic) {}
					input.close();
				}, function(_) {});
				return parsed;
			}
			var bytes:haxe.io.Bytes = null;
			var reloadBackend = routedThroughPacks ? backend : source;
			if (reloadBackend != null) reloadBackend.loadBytes(path, function(value) bytes = value, function(_) {});
			return bytes != null ? gx.textures.CompressedTextureParser.parse(bytes, path) : null;
		});
		payload.releaseAfterUpload = true;
	}
	#end

	private function collectTextureCandidates(entry:AssetCatalogEntry, fallbackPath:String):Array<PackedTextureVariant>
	{
		var results:Array<PackedTextureVariant> = [];
		if (entry != null && entry.textureVariants != null)
		{
			for (variant in entry.textureVariants)
			{
				if (variant == null || variant.path == null || variant.path.length == 0) continue;
				if (!supportsTextureVariant(variant.family)) continue;
				appendUniqueTextureCandidate(results, variant.family, variant.path);
			}
		}

		if (fallbackPath != null && fallbackPath.length > 0)
		{
			appendUniqueTextureCandidate(results, PackedTextureVariantFamily.RAW, fallbackPath);
		}
		return results;
	}

	@:allow(gx.textures.TextureStream)
	private function findCookedStreamPath(ref:AssetRef<Texture>):String
	{
		var entry = catalogValue != null ? catalogValue.getEntry(ref) : null;
		if (entry == null || entry.kind != AssetKind.TEXTURE || getResidentEntry(entry) != entry
			|| entry.decoderTypeName != null || getCachedEntryValue(entry) != null || pendingLoads.exists(entry.id))
			return null;
		var candidates = collectTextureCandidates(entry, entry.runtimePath);
		var first = candidates[0];
		return first != null && first.family == PackedTextureVariantFamily.RGBA8_KTX2 ? first.path : null;
	}

	@:allow(gx.textures.TextureStream)
	private function leaseTexture(ref:AssetRef<Texture>, queue:TextureUploadQueue, runtime:GraphaxeRuntime):AssetTextureLease
	{
		var entry = requireEntry(ref);
		if (entry == null || (entry.kind != AssetKind.TEXTURE && entry.kind != AssetKind.SUB_TEXTURE))
			throw new AssetError("A texture stream requires a valid typed texture reference.");
		var resident = getResidentEntry(entry);
		if (resident == null) throw new AssetError("A texture stream requires a live asset catalog entry.");
		var key = entry.logicalPath;
		var shared = sharedTextures.get(key);
		if (shared == null)
		{
			var path = queue != null ? findCookedStreamPath(ref) : null;
			var direct = entry.kind == AssetKind.TEXTURE;
			var wasCached = getCachedEntryValue(entry) != null || pendingLoads.exists(resident.id);
			shared = new SharedAssetTexture(this, resident.logicalPath, path, queue, runtime, wasCached,
				function(ready, failed) loadTyped(ref, ready, failed, AssetLoadPolicy.DEFAULT, false),
				function(texture) { if (direct) textures.set(key, texture); },
				function(record)
				{
					if (disposed || sharedTextures.get(key) != record || record.leased || record.managedLoadPending) return;
					if (!direct)
					{
						sharedTextures.remove(key);
						record.dispose();
					}
					else if (!record.keepCached) evictResident(resident);
				});
			sharedTextures.set(key, shared);
		}
		return shared.acquire();
	}

	private function keepSharedTextureCached(key:String):Void
	{
		var shared = sharedTextures.get(key);
		if (shared != null) shared.keepCached = true;
	}

	private function appendUniqueTextureCandidate(candidates:Array<PackedTextureVariant>, family:PackedTextureVariantFamily, path:String):Void
	{
		if (path == null || path.length == 0) return;
		for (candidate in candidates)
		{
			if (candidate != null && candidate.path == path) return;
		}
		candidates.push(new PackedTextureVariant(family, path));
	}

	/**
	 * Whether this manager can load textures of `family` on its render context: always for raw images, for BC7 or
	 * ASTC only where the GPU decodes them. An app that makes its own variants (`gx.textures.Bc7Encoder`) loads the
	 * compressed file where this is true and the image where it is not.
	 */
	public function supportsTextureFamily(family:PackedTextureVariantFamily):Bool
	{
		return supportsTextureVariant(family);
	}

	private function supportsTextureVariant(family:PackedTextureVariantFamily):Bool
	{
		if (family == null || family == PackedTextureVariantFamily.RAW || family == PackedTextureVariantFamily.RGBA8_KTX2) return true;
		return renderContext != null && renderContext.supportsPackedTextureFamily(family);
	}

	private function appendBundleDiagnostics(parts:Array<String>, residentId:Int):Void
	{
		if (catalogValue == null || parts == null) return;
		var matched:Array<String> = [];
		for (bundle in catalogValue.bundles)
		{
			if (bundle == null || bundle.entryIds == null) continue;
			for (entryId in bundle.entryIds)
			{
				var bundleEntry = catalogValue.getEntry(cast entryId);
				var bundleResident = getResidentEntry(bundleEntry);
				if (bundleResident == null || bundleResident.id != residentId) continue;
				matched.push(bundle.name + ":" + getInt(bundlePins, bundle.id));
				break;
			}
		}

		if (matched.length > 0)
		{
			parts.push("bundles=" + matched.join("|"));
		}
	}

	private function appendResidentCacheDiagnostics(parts:Array<String>, entry:AssetCatalogEntry, resident:AssetCatalogEntry):Void
	{
		if (parts == null || resident == null) return;

		switch (resident.kind)
		{
			case AssetKind.TEXTURE:
				var cachedTexture = textures.get(resident.logicalPath);
				parts.push("cachedTexture=" + (cachedTexture != null));
				if (cachedTexture != null) parts.push("cachedTextureDisposed=" + (cachedTexture.data == null));
			case AssetKind.ATLAS:
				var cachedAtlas = atlases.get(resident.logicalPath);
				parts.push("cachedAtlas=" + (cachedAtlas != null));
				if (cachedAtlas != null)
				{
					parts.push("cachedAtlasTextureDisposed=" + (cachedAtlas.texture == null || cachedAtlas.texture.data == null));
					if (entry != null && entry.kind == AssetKind.SUB_TEXTURE && entry.subTextureName != null)
					{
						parts.push("cachedSubTexture=" + (cachedAtlas.getTexture(entry.subTextureName) != null));
					}
				}
			case AssetKind.BITMAP_FONT:
				parts.push("cachedBitmapFont=" + (bitmapFonts.get(resident.logicalPath) != null));
				var bitmapFontTexture = textures.get(resident.logicalPath + "@texture");
				parts.push("cachedBitmapFontTexture=" + (bitmapFontTexture != null));
			case AssetKind.PARTICLE_EFFECT:
				parts.push("cachedParticleEffect=" + (particleEffects.get(resident.logicalPath) != null));
				var particleTexture = textures.get(resident.logicalPath + "@texture");
				parts.push("cachedParticleTexture=" + (particleTexture != null));
			case AssetKind.FONT:
				parts.push("cachedFont=" + (fonts.get(resident.logicalPath) != null));
			case AssetKind.SOUND:
				parts.push("cachedSound=" + (sounds.get(resident.logicalPath) != null));
			case AssetKind.BITMAP_DATA:
				parts.push("cachedBitmapData=" + (bitmapData.get(resident.logicalPath) != null));
			case AssetKind.TEXT:
				parts.push("cachedText=" + (texts.get(resident.logicalPath) != null));
			case AssetKind.XML:
				parts.push("cachedXml=" + (xmlData.get(resident.logicalPath) != null));
			case AssetKind.JSON:
				parts.push("cachedJson=" + (jsonData.get(resident.logicalPath) != null));
			case AssetKind.MANIFEST:
				parts.push("cachedManifest=" + (manifests.get(resident.logicalPath) != null));
			case AssetKind.BYTES:
				parts.push("cachedBytes=" + (bytesData.get(resident.logicalPath) != null));
			default:
		}
	}

	private function isCompressedTexturePath(path:String):Bool
	{
		if (path == null || path.length == 0) return false;
		var extension = haxe.io.Path.extension(path).toLowerCase();
		return extension == "dds" || extension == "ktx" || extension == "ktx2";
	}

	private function resolveLoadedValue(entry:AssetCatalogEntry, loaded:Dynamic):Dynamic
	{
		if (entry == null) return loaded;
		if (entry.kind == AssetKind.SUB_TEXTURE)
		{
			// Loaded past the cache, the view is the only hold on the texture, so it is the one that disposes it
			if (Std.isOfType(loaded, Texture)) return createTextureView(entry, cast loaded, true);
			var atlas:TextureAtlas = cast loaded;
			return atlas != null ? atlas.getTexture(entry.subTextureName) : null;
		}
		if (entry.decoderMethodPath != null && entry.decoderMethodPath.length > 0)
		{
			return decodeEntry(entry, loaded);
		}
		return loaded;
	}

	private function getCachedEntryValue(entry:AssetCatalogEntry):Dynamic
	{
		if (entry == null) return null;
		if (entry.decoderMethodPath != null && entry.decoderMethodPath.length > 0)
		{
			var decoded = decodedData.get(entry.id);
			if (decoded != null) return decoded;
		}

		return switch (entry.kind)
		{
			case AssetKind.TEXT: texts.get(entry.logicalPath);
			case AssetKind.BYTES: bytesData.get(entry.logicalPath);
			case AssetKind.XML: xmlData.get(entry.logicalPath);
			case AssetKind.JSON:
				if (entry.decoderMethodPath != null && entry.decoderMethodPath.length > 0) decodedData.get(entry.id) else jsonData.get(entry.logicalPath);
			case AssetKind.MANIFEST: manifests.get(entry.logicalPath);
			case AssetKind.BITMAP_DATA: bitmapData.get(entry.logicalPath);
			case AssetKind.FONT: fonts.get(entry.logicalPath);
			case AssetKind.BITMAP_FONT: bitmapFonts.get(entry.logicalPath);
			case AssetKind.PARTICLE_EFFECT: particleEffects.get(entry.logicalPath);
			case AssetKind.TEXTURE: textures.get(entry.logicalPath);
			case AssetKind.SOUND: sounds.get(entry.logicalPath);
			case AssetKind.ATLAS: atlases.get(entry.logicalPath);
			case AssetKind.SUB_TEXTURE:
				var resident = getResidentEntry(entry);
				if (resident != null && resident.kind == AssetKind.TEXTURE)
				{
					createTextureView(entry, textures.get(resident.logicalPath), false);
				}
				else
				{
					var atlas = resident != null ? atlases.get(resident.logicalPath) : null;
					atlas != null ? atlas.getTexture(entry.subTextureName) : null;
				}
			default: null;
		};
	}

	/** A picture the build cropped, or keeps as another's mirror image, drawn from the texture of its file. */
	private static function createTextureView(entry:AssetCatalogEntry, texture:Texture, ownsData:Bool):Texture
	{
		if (texture == null || texture.data == null) return null;
		return new Texture(texture.data, texture.region.clone(), entry.frame, ownsData, false, entry.flipX, entry.flipY);
	}

	private function getResidentEntry(entry:AssetCatalogEntry):AssetCatalogEntry
	{
		if (entry == null || catalogValue == null) return entry;
		var residentId = entry.residentId >= 0 ? entry.residentId : entry.id;
		return catalogValue.getEntry(cast residentId);
	}

	private function requireEntry<T>(ref:AssetRef<T>):AssetCatalogEntry
	{
		if (catalogValue == null || !ref.isValid()) return null;
		return catalogValue.getEntry(ref);
	}

	private function requireBundle(ref:AssetBundleRef):AssetCatalogBundle
	{
		if (catalogValue == null || !ref.isValid()) return null;
		return catalogValue.getBundle(ref);
	}

	private function createMissingRefError<T>(ref:AssetRef<T>, action:String):AssetError
	{
		var caller = describeRequestCaller();
		return new AssetError(describeRefLabel(ref) + " could not be resolved by the active asset catalog during " + action
			+ ". " + (caller != null ? "Requested by " + caller + ". " : "")
			+ "Likely causes: no catalog is attached, the runtime lost its catalog after startup, or the generated refs are out of sync with the active catalog. "
			+ __describeRefState(ref));
	}

	private function createMissingBundleError(ref:AssetBundleRef, action:String):AssetError
	{
		var caller = describeRequestCaller();
		return new AssetError(describeBundleLabel(ref) + " could not be resolved by the active asset catalog during " + action
			+ ". " + (caller != null ? "Requested by " + caller + ". " : "")
			+ "Likely causes: no catalog is attached, the runtime lost its catalog after startup, or the generated bundle refs are out of sync with the active catalog. "
			+ __describeBundleState(ref));
	}

	private function appendLastKnownRefDiagnostics<T>(parts:Array<String>, ref:AssetRef<T>):Void
	{
		if (lastKnownCatalogValue != null)
		{
			parts.push("lastCatalogPackage=" + lastKnownCatalogValue.packageName);
			parts.push("lastCatalogEntries=" + lastKnownCatalogValue.entries.length);
			parts.push("lastCatalogBundles=" + lastKnownCatalogValue.bundles.length);
			var lastEntry = lastKnownCatalogValue.getEntry(ref);
			if (lastEntry != null) parts.push("lastKnownEntry=" + lastEntry.logicalPath);
		}
		if (lastCatalogChangeContext != null) parts.push("lastCatalogChange=" + lastCatalogChangeContext);
	}

	private function appendLastKnownBundleDiagnostics(parts:Array<String>, bundle:AssetBundleRef):Void
	{
		if (lastKnownCatalogValue != null)
		{
			parts.push("lastCatalogPackage=" + lastKnownCatalogValue.packageName);
			parts.push("lastCatalogEntries=" + lastKnownCatalogValue.entries.length);
			parts.push("lastCatalogBundles=" + lastKnownCatalogValue.bundles.length);
			var lastBundle = lastKnownCatalogValue.getBundle(bundle);
			if (lastBundle != null) parts.push("lastKnownBundle=" + lastBundle.name);
		}
		if (lastCatalogChangeContext != null) parts.push("lastCatalogChange=" + lastCatalogChangeContext);
	}

	private function describeRefLabel<T>(ref:AssetRef<T>):String
	{
		var logicalPath = resolveRefLogicalPath(ref);
		return logicalPath != null ? "Asset ref#" + ref.id + " (" + logicalPath + ")" : "Asset ref#" + ref.id;
	}

	private function describeBundleLabel(bundle:AssetBundleRef):String
	{
		var bundleName = resolveBundleName(bundle);
		return bundleName != null ? "Asset bundle ref#" + bundle.id + " (" + bundleName + ")" : "Asset bundle ref#" + bundle.id;
	}

	private function resolveRefLogicalPath<T>(ref:AssetRef<T>):String
	{
		var entry = requireEntry(ref);
		if (entry != null) return entry.logicalPath;
		if (lastKnownCatalogValue == null || !ref.isValid()) return null;
		var lastEntry = lastKnownCatalogValue.getEntry(ref);
		return lastEntry != null ? lastEntry.logicalPath : null;
	}

	private function resolveBundleName(bundle:AssetBundleRef):String
	{
		var bundleEntry = requireBundle(bundle);
		if (bundleEntry != null) return bundleEntry.name;
		if (lastKnownCatalogValue == null || !bundle.isValid()) return null;
		var lastBundle = lastKnownCatalogValue.getBundle(bundle);
		return lastBundle != null ? lastBundle.name : null;
	}

	private function describeRequestCaller():String
	{
		return describeStackFrames(1);
	}

	private function describeCatalogChange(action:String):String
	{
		var callers = describeStackFrames(2);
		return callers != null ? action + " via " + callers : action;
	}

	private function describeStackFrames(limit:Int):String
	{
		var frames:Array<String> = [];
		for (item in CallStack.callStack())
		{
			var text = formatStackFrame(item);
			if (text == null || text.length == 0) continue;
			if (text.indexOf("gx.assets.AssetManager") >= 0) continue;
			if (text.indexOf("haxe.CallStack") >= 0) continue;
			if (text.indexOf("haxe.Exception") >= 0) continue;
			frames.push(text);
			if (frames.length >= limit) break;
		}
		return frames.length > 0 ? frames.join(" <- ") : null;
	}

	private function formatStackFrame(item:Dynamic):String
	{
		var text = CallStack.toString([item]);
		if (text == null) return null;
		text = StringTools.replace(text, "\r", " ");
		text = StringTools.replace(text, "\n", " ");
		while (text.indexOf("  ") >= 0)
		{
			text = StringTools.replace(text, "  ", " ");
		}
		return StringTools.trim(text);
	}

	private function collectNames<T>(map:Map<String, T>, prefix:String):Array<String>
	{
		var names:Array<String> = [];
		for (name in map.keys())
		{
			if (prefix == "" || StringTools.startsWith(name, prefix))
			{
				names.push(name);
			}
		}

		names.sort(function(left:String, right:String):Int
		{
			if (left < right) return -1;
			if (left > right) return 1;
			return 0;
		});
		return names;
	}

	private function refreshDecodedCache(name:String):Void
	{
		if (catalogValue == null || name == null || name.length == 0) return;
		var entry = catalogValue.entry(name);
		if (entry == null || entry.decoderMethodPath == null || entry.decoderMethodPath.length == 0) return;
		var source = getDecoderSource(entry);
		if (source != null) decodedData.set(entry.id, decodeEntry(entry, source));
	}

	private function refreshAllDecodedCache():Void
	{
		if (catalogValue == null) return;
		for (entry in catalogValue.entries)
		{
			if (entry == null || entry.decoderMethodPath == null || entry.decoderMethodPath.length == 0) continue;
			var source = getDecoderSource(entry);
			if (source != null) decodedData.set(entry.id, decodeEntry(entry, source));
		}
	}

	private function removeDecodedCache(name:String):Void
	{
		if (catalogValue == null || name == null || name.length == 0) return;
		var entry = catalogValue.entry(name);
		if (entry != null) decodedData.remove(entry.id);
	}

	private function decodeEntry(entry:AssetCatalogEntry, source:Dynamic):Dynamic
	{
		if (entry == null || entry.decoderMethodPath == null || entry.decoderMethodPath.length == 0) return source;
		var lastDot = entry.decoderMethodPath.lastIndexOf(".");
		if (lastDot <= 0 || lastDot >= entry.decoderMethodPath.length - 1)
		{
			throw new AssetError("Invalid asset decoder `" + entry.decoderMethodPath + "` for `" + entry.logicalPath + "`.");
		}

		var className = entry.decoderMethodPath.substr(0, lastDot);
		var methodName = entry.decoderMethodPath.substr(lastDot + 1);
		var decoderClass = Type.resolveClass(className);
		if (decoderClass == null)
		{
			throw new AssetError("Could not resolve asset decoder class `" + className + "` for `" + entry.logicalPath + "`.");
		}

		var method = Reflect.field(decoderClass, methodName);
		if (method == null)
		{
			throw new AssetError("Could not resolve asset decoder method `" + entry.decoderMethodPath + "` for `" + entry.logicalPath + "`.");
		}

		try
		{
			return Reflect.callMethod(decoderClass, method, [source]);
		}
		catch (error:Dynamic)
		{
			throw new AssetError("Failed to decode `" + entry.logicalPath + "` with `" + entry.decoderMethodPath + "`: " + Std.string(error));
		}
	}

	private function getDecoderSource(entry:AssetCatalogEntry):Dynamic
	{
		if (entry == null || entry.decoderSource == null) return null;
		return switch (entry.decoderSource)
		{
			case AssetKind.TEXT: texts.get(entry.logicalPath);
			case AssetKind.BYTES: bytesData.get(entry.logicalPath);
			case AssetKind.XML: xmlData.get(entry.logicalPath);
			case AssetKind.JSON: jsonData.get(entry.logicalPath);
			case AssetKind.MANIFEST: manifests.get(entry.logicalPath);
			default: null;
		};
	}

	private function evictResident(entry:AssetCatalogEntry):Bool
	{
		if (entry == null) return false;
		var residentId = entry.residentId >= 0 ? entry.residentId : entry.id;
		if (getInt(residentPins, residentId) > 0) return false;
		if (entry.kind == AssetKind.ATLAS || entry.kind == AssetKind.TEXTURE)
			for (record in sharedTextures)
				if (record.ownerPath == entry.logicalPath && record.leased) return false;
		var shared = entry.kind == AssetKind.TEXTURE ? sharedTextures.get(entry.logicalPath) : null;
		if (shared != null)
		{
			if (shared.leased || shared.managedLoadPending) return false;
			sharedTextures.remove(entry.logicalPath);
			shared.dispose();
		}

		switch (entry.kind)
		{
			case AssetKind.TEXT:
				texts.remove(entry.logicalPath);
			case AssetKind.BYTES:
				bytesData.remove(entry.logicalPath);
			case AssetKind.XML:
				xmlData.remove(entry.logicalPath);
			case AssetKind.JSON:
				jsonData.remove(entry.logicalPath);
				decodedData.remove(entry.id);
			case AssetKind.MANIFEST:
				manifests.remove(entry.logicalPath);
			case AssetKind.BITMAP_DATA:
				var data = bitmapData.get(entry.logicalPath);
				bitmapData.remove(entry.logicalPath);
				if (data != null) data.dispose();
			case AssetKind.FONT:
				fonts.remove(entry.logicalPath);
			case AssetKind.BITMAP_FONT:
				bitmapFonts.remove(entry.logicalPath);
				var bitmapFontTexture = textures.get(entry.logicalPath + "@texture");
				textures.remove(entry.logicalPath + "@texture");
				texts.remove(entry.logicalPath + "@xml");
				if (bitmapFontTexture != null) bitmapFontTexture.dispose();
			case AssetKind.PARTICLE_EFFECT:
				particleEffects.remove(entry.logicalPath);
				var particleTexture = textures.get(entry.logicalPath + "@texture");
				textures.remove(entry.logicalPath + "@texture");
				xmlData.remove(entry.logicalPath + "@xml");
				if (particleTexture != null) particleTexture.dispose();
			case AssetKind.TEXTURE:
				var texture = textures.get(entry.logicalPath);
				textures.remove(entry.logicalPath);
				if (texture != null) texture.dispose();
			case AssetKind.SOUND:
				var sound = sounds.get(entry.logicalPath);
				sounds.remove(entry.logicalPath);
				if (sound != null) sound.dispose();
			case AssetKind.ATLAS:
				var atlas = atlases.get(entry.logicalPath);
				atlases.remove(entry.logicalPath);
				textures.remove(entry.logicalPath + "@texture");
				texts.remove(entry.logicalPath + "@xml");
				if (atlas != null) atlas.dispose();
			case AssetKind.SUB_TEXTURE:
				return evictResident(getResidentEntry(entry));
			default:
		}

		return true;
	}

	private function collectResidentIds(entryIds:Array<Int>):Array<Int>
	{
		var results:Array<Int> = [];
		if (catalogValue == null || entryIds == null) return results;
		for (entryId in entryIds)
		{
			var entry = catalogValue.getEntry(cast entryId);
			var resident = getResidentEntry(entry);
			if (resident != null && results.indexOf(resident.id) == -1) results.push(resident.id);
		}
		return results;
	}

	private function attachSoundEngine(sound:ISound):Void
	{
		var clip = Std.downcast(sound, Sound);
		if (clip != null && audioEngine != null)
		{
			clip.engine = audioEngine;
		}
	}

	private static inline function getInt(map:IntMap<Int>, key:Int):Int
	{
		return map.exists(key) ? map.get(key) : 0;
	}

	private function get_catalog():AssetCatalog
	{
		return catalogValue;
	}

	private function get_isQueueActive():Bool
	{
		return defaultLoadOperation != null ? defaultLoadOperation.isActive : false;
	}

	private function get_queuedItemCount():Int
	{
		return defaultLoadOperation != null ? defaultLoadOperation.queuedItemCount : 0;
	}
}

private class PendingTypedLoad
{
	public var requestedEntryId:Int;
	private var onComplete:Dynamic->Void;
	private var onError:Dynamic->Void;

	public function new(requestedEntryId:Int, onComplete:Dynamic->Void, onError:Dynamic->Void)
	{
		this.requestedEntryId = requestedEntryId;
		this.onComplete = onComplete;
		this.onError = onError;
	}

	public function complete(value:Dynamic):Void
	{
		if (onComplete != null) onComplete(value);
	}

	public function fail(error:Dynamic):Void
	{
		if (onError != null) onError(error);
	}
}
