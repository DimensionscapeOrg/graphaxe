package gx.textures;

import haxe.io.Path;
import gx.assets.AssetManager;
import gx.assets._internal.LoadCallback;
import gx.display.BitmapData;
import gx.errors.ArgumentError;
import gx.errors.StateError;
import gx.events.EventDispatcher;
import gx.events.TextureBookEvent;
import gx.runtime.GraphaxeRuntime;
import gx.textures._internal.TextureArrayLayerAllocator;
import gx.textures._internal.TextureBookSupport;

/**
 * Canonical batching container for one compatibility domain of whole-texture pages.
 *
 * A `TextureBook` is the user-friendly texture-array/book surface for same-sized whole textures.
 * Every page publishes exactly one addressable entry.
 *
 * @event gx.events.TextureBookEvent.CHANGE Dispatched when pages or entries are added,
 * removed, or when the whole book is cleared.
 */
class TextureBook extends EventDispatcher
{
	private static var nextTempBitmapId:Int = 0;
	private static var nextTempTextureId:Int = 0;

	private var assetManager:AssetManager;
	private var disposed:Bool = false;
	private var entries:Map<String, TextureBookEntry>;
	private var entryIds:Array<String>;
	private var entryIndexById:Map<String, Int>;
	/** One for each texture array the pages are in. */
	private var familyAllocators:Array<TextureArrayLayerAllocator> = [];
	private var familyId:String;
	private var familiesMade:Int = 0;
	/** A family whose pages are being emptied: pages are added to it only where no other has room. */
	private var closingFamily:TextureArrayFamily;
	private var pageIds:Array<String>;
	private var pageIndexById:Map<String, Int>;
	private var pages:Map<String, TextureBookPage>;
	private var runtime:GraphaxeRuntime;

	/** Whether the current runtime can honor `ADVANCED` array-backed batching for this book. */
	public var advancedSupported(get, never):Bool;
	/** Monotonic revision that increments whenever published texture content changes. */
	public var contentRevision(default, null):Int = 0;
	/**
	 * Shared array family when `ADVANCED` batching is active, otherwise `null`. A book with more pages than a family has room
	 * for (`TextureBookOptions.layersPerFamily`) has several: this is the oldest, and a page says which it is in.
	 */
	public var family(default, null):TextureArrayFamily;
	/** Monotonic revision that increments whenever page or entry layout changes. */
	public var layoutRevision(default, null):Int = 0;
	/** Construction options cloned into this book at creation time. */
	public var options(default, null):TextureBookOptions;
	/** Number of registered pages currently stored in the book. */
	public var pageCount(get, never):Int;
	/** Requested batching mode before runtime capability fallback is applied. */
	public var requestedMode(default, null):TextureBatchMode;
	/** Effective batching mode after runtime capability fallback is applied. */
	public var resolvedMode(default, null):TextureBatchMode;
	/** Number of addressable textures currently published by the book. */
	public var textureCount(get, never):Int;

	/** Creates a new whole-texture batching book. */
	public function new(?assetManager:AssetManager, ?options:TextureBookOptions, ?runtime:GraphaxeRuntime)
	{
		super();
		this.assetManager = assetManager;
		this.options = options != null ? options.clone() : new TextureBookOptions();
		this.runtime = runtime;
		this.requestedMode = this.options.mode;
		this.resolvedMode = this.options.resolveMode(runtime);
		this.entries = new Map();
		this.entryIds = [];
		this.entryIndexById = new Map();
		this.pages = new Map();
		this.pageIds = [];
		this.pageIndexById = new Map();

		if (this.options.usesTextureArray(runtime))
		{
			familyId = this.options.familyId;
			if (familyId == null || familyId.length == 0)
			{
				familyId = TextureBookSupport.buildAnonymousFamilyId("texture-book-family", this.options.pageWidth, this.options.pageHeight);
			}
			family = openFamily().family;
		}
	}

	/**
	 * Snapshots bitmap data into a whole-texture page and publishes it under the same page and entry id.
	 *
	 * @param id Stable page and entry id.
	 * @param bitmapData Bitmap source to snapshot.
	 * @return Published texture for the new entry.
	 */
	public function addBitmapData(id:String, bitmapData:BitmapData):Texture
	{
		ensureActive();
		if (bitmapData == null) throw new ArgumentError("TextureBook.addBitmapData requires BitmapData.");
		var texture = bitmapData.toTexture(new TextureOptions(options.scale, false, bitmapData.premultipliedAlpha));
		var caught:Dynamic = null;
		try
		{
			addTexturePage(id, texture, id, true);
		}
		catch (error:Dynamic)
		{
			caught = error;
		}
		if (caught != null)
		{
			texture.dispose();
			throw caught;
		}
		return getTexture(id);
	}

	/**
	 * Registers one whole texture as both a page and an addressable entry.
	 *
	 * @param id Stable page and entry id.
	 * @param texture Whole texture to publish.
	 * @param ownsAsset Whether the book should dispose the texture when the page is removed.
	 * @return Published texture for the new entry.
	 */
	public function addTexture(id:String, texture:Texture, ownsAsset:Bool = false):Texture
	{
		addTexturePage(id, texture, id, ownsAsset);
		return getTexture(id);
	}

	/**
	 * Registers one whole texture page.
	 *
	 * Every page produces exactly one entry. By default the entry id matches the page id, but you
	 * can override it when the lookup surface should differ from the page name.
	 *
	 * @param pageId Stable page id.
	 * @param texture Whole root texture for the page.
	 * @param entryId Optional addressable entry id. Defaults to `pageId`.
	 * @param ownsAsset Whether the book should dispose the texture when the page is removed.
	 * @return Registered page descriptor.
	 */
	public function addTexturePage(pageId:String, texture:Texture, ?entryId:String, ownsAsset:Bool = false):TextureBookPage
	{
		ensureActive();
		if (texture == null) throw new ArgumentError("TextureBook.addTexturePage requires a Texture.");
		validateUniquePageId(pageId);
		var resolvedEntryId = entryId != null ? entryId : pageId;
		validateUniqueEntryId(resolvedEntryId);
		validateCompatiblePageTexture(texture, pageId);

		var allocator = family != null ? findFamilyWithRoom() : null;
		var layer = allocator != null ? allocator.allocate() : -1;
		if (allocator != null)
		{
			try texture.assignArrayFamily(allocator.family, layer)
			catch (error:Dynamic)
			{
				allocator.release(layer);
				throw error;
			}
		}

		var page = new TextureBookPage(this, pageId, texture, layer, ownsAsset, allocator != null ? allocator.family : null);
		registerPage(page);
		var entry = new TextureBookEntry(this, resolvedEntryId, texture, page);
		registerEntry(entry);
		page.__attachEntry(entry);
		contentRevision++;
		layoutRevision++;
		dispatchChange(TextureResourceChangeType.PAGE_ADDED, page, null);
		dispatchChange(TextureResourceChangeType.ENTRY_ADDED, page, entry);
		return page;
	}

	/** Removes every registered page and entry from the book. */
	public function clear():Void
	{
		ensureActive();
		var registeredPages = pageIds.copy();
		for (pageId in registeredPages)
		{
			removePage(pageId, false);
		}
		contentRevision++;
		layoutRevision++;
		dispatchChange(TextureResourceChangeType.CLEARED, null, null);
	}

	/** Disposes the book, all registered pages, and any owned assets. */
	public function dispose():Void
	{
		if (disposed) return;
		clear();
		for (allocator in familyAllocators) allocator.dispose();
		familyAllocators = [];
		family = null;
		pages = null;
		entries = null;
		pageIds = null;
		entryIds = null;
		pageIndexById = null;
		entryIndexById = null;
		assetManager = null;
		runtime = null;
		disposed = true;
	}

	/** Returns the entry registered under `id`, or `null` when unknown. */
	public function getEntry(id:String):TextureBookEntry
	{
		ensureActive();
		return id != null ? entries.get(id) : null;
	}

	/** Returns the entry at a dense zero-based index, or `null` when out of range. */
	public function getEntryAt(index:Int):TextureBookEntry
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

	/** Returns the page registered under `id`, or `null` when unknown. */
	public function getPage(id:String):TextureBookPage
	{
		ensureActive();
		return id != null ? pages.get(id) : null;
	}

	/** Returns the page at a dense zero-based index, or `null` when out of range. */
	public function getPageAt(index:Int):TextureBookPage
	{
		ensureActive();
		return getPage(getPageIdAt(index));
	}

	/** Returns the stable page id at a dense zero-based index, or `null` when out of range. */
	public function getPageIdAt(index:Int):String
	{
		ensureActive();
		return index >= 0 && index < pageIds.length ? pageIds[index] : null;
	}

	/** Returns a copy of all registered page ids in dense index order. */
	public function getPageIds():Array<String>
	{
		ensureActive();
		return pageIds.copy();
	}

	/** Returns the dense zero-based index for a page id, or `-1` when unknown. */
	public function getPageIndex(id:String):Int
	{
		ensureActive();
		return id != null && pageIndexById.exists(id) ? pageIndexById.get(id) : -1;
	}

	/** Returns the published texture for an entry id, or `null` when unknown. */
	public function getTexture(id:String):Texture
	{
		ensureActive();
		var entry = id != null ? entries.get(id) : null;
		return entry != null ? entry.texture : null;
	}

	/** @return `true` when a page with the given id is registered. */
	public function hasPage(id:String):Bool
	{
		ensureActive();
		return id != null && pages.exists(id);
	}

	/** @return `true` when an entry with the given id is registered. */
	public function hasTexture(id:String):Bool
	{
		ensureActive();
		return id != null && entries.exists(id);
	}

	/**
	 * Loads one whole-texture entry asynchronously.
	 *
	 * The loaded texture becomes both the page texture and the published entry texture.
	 */
	public function loadTexture(id:String, path:String, onComplete:Texture->Void, ?onError:Dynamic->Void, ownsAsset:Bool = true):Void
	{
		loadTexturePage(id, path, function(page)
		{
			if (onComplete != null) onComplete(page != null ? page.texture : null);
		}, onError, id, ownsAsset);
	}

	/**
	 * Loads one whole-texture page asynchronously.
	 *
	 * @param pageId Stable page id.
	 * @param path Asset or filesystem path to load.
	 * @param onComplete Callback that receives the registered page descriptor.
	 * @param onError Optional callback that receives load failures.
	 * @param entryId Optional addressable entry id. Defaults to `pageId`.
	 * @param ownsAsset Whether the book should dispose the texture when the page is removed.
	 */
	public function loadTexturePage(pageId:String, path:String, onComplete:TextureBookPage->Void, ?onError:Dynamic->Void, ?entryId:String, ownsAsset:Bool = true):Void
	{
		ensureActive();
		if (path == null || path.length == 0)
		{
			throw new ArgumentError("TextureBook.loadTexturePage requires a non-empty path.");
		}
		var fail = onError != null ? onError : function(_:Dynamic) {};
		// Whoever is told of it may throw. By then it is in use, so it is told outside of what lets go of it
		var told = LoadCallback.guard(onComplete, onError);
		// What arrives once this is disposed still has to be let go of, and is told as a failure
		var assets = assetManager;
		if (TextureBookSupport.isCompressedTexturePath(path))
		{
			var tempName = buildTempTextureName(pageId);
			loadCompressedTexturePath(path, tempName, function(texture)
			{
				var page:TextureBookPage;
				try
				{
					page = addTexturePage(pageId, texture, entryId, ownsAsset);
				}
				catch (error:Dynamic)
				{
					texture.dispose();
					fail(error);
					return;
				}
				told(page);
			}, fail);
			return;
		}

		if (assets != null)
		{
			var tempName = buildTempTextureName(pageId);
			assets.fetchTexture(tempName, path, function(texture)
			{
				var page:TextureBookPage;
				try
				{
					page = addTexturePage(pageId, texture, entryId, ownsAsset);
				}
				catch (error:Dynamic)
				{
					assets.removeTexture(tempName, true);
					fail(error);
					return;
				}
				assets.removeTexture(tempName, false);
				told(page);
			}, function(error:Dynamic)
			{
				assets.removeTexture(tempName, true);
				fail(error);
			});
			return;
		}

		Texture.loadFromFile(path, false, false, options.scale).onComplete(function(texture)
		{
			var page:TextureBookPage;
			try
			{
				page = addTexturePage(pageId, texture, entryId, ownsAsset);
			}
			catch (error:Dynamic)
			{
				texture.dispose();
				fail(error);
				return;
			}
			told(page);
		}).onError(fail);
	}

	/**
	 * Removes one registered page and its published entry.
	 *
	 * @param pageId Stable page id to remove.
	 * @param disposeAsset Whether to dispose the page texture even when the page was not marked as owned.
	 */
	public function removePage(pageId:String, disposeAsset:Bool = false):Void
	{
		ensureActive();
		var page = pages.get(pageId);
		if (page == null) return;
		var entry = page.entry;
		if (entry != null) unregisterEntry(entry, true);
		unregisterPage(page);
		if (page.family != null && page.texture != null && page.texture.data != null && page.texture.data.arrayFamily == page.family)
		{
			page.texture.clearArrayFamily();
		}
		if (disposeAsset || page.ownsAsset)
		{
			if (page.texture != null) page.texture.dispose();
		}
		contentRevision++;
		layoutRevision++;
		dispatchChange(TextureResourceChangeType.PAGE_REMOVED, page, null);
		page.__detach();
	}

	private function get_advancedSupported():Bool
	{
		return options != null && options.supportsAdvanced(runtime);
	}

	private function get_pageCount():Int
	{
		return pageIds.length;
	}

	private function get_textureCount():Int
	{
		return entryIds.length;
	}

	private static function buildTempTextureName(id:String):String
	{
		var nextId = nextTempTextureId++;
		var safeId = id != null ? id : "texture";
		return "__textureBook/" + safeId + "/texture/" + nextId;
	}

	private inline function ensureActive():Void
	{
		if (disposed) throw new StateError("TextureBook has been disposed.");
	}

	private function dispatchChange(changeType:TextureResourceChangeType, ?page:TextureBookPage, ?entry:TextureBookEntry):Void
	{
		dispatchEvent(new TextureBookEvent(this, changeType, page, entry));
	}

	private function isCompatibleScale(texture:Texture):Bool
	{
		return texture != null && Math.abs(texture.scale - options.scale) <= 0.00001;
	}

	private function loadCompressedTexturePath(path:String, tempName:String, onComplete:Texture->Void, onError:Dynamic->Void):Void
	{
		var assets = assetManager;
		var resolveTexture = function(bytes:haxe.io.Bytes)
		{
			var texture:Texture;
			try
			{
				texture = Texture.fromCompressedBytes(bytes, path, new TextureOptions(options.scale, false, false));
			}
			catch (error:Dynamic)
			{
				onError(error);
				return;
			}
			onComplete(texture);
		};

		if (assets != null)
		{
			assets.fetchBytes(tempName, path, function(bytes)
			{
				assets.removeBytes(tempName);
				resolveTexture(bytes);
			}, function(error:Dynamic)
			{
				assets.removeBytes(tempName);
				onError(error);
			});
			return;
		}

		#if sys
		var bytes:haxe.io.Bytes;
		try
		{
			bytes = sys.io.File.getBytes(path);
		}
		catch (error:Dynamic)
		{
			onError(error);
			return;
		}
		resolveTexture(bytes);
		#else
		onError(new StateError("TextureBook compressed texture loading requires an AssetManager on this target."));
		#end
	}

	private function registerEntry(entry:TextureBookEntry):Void
	{
		entries.set(entry.id, entry);
		entry.__setIndex(entryIds.length);
		entryIds.push(entry.id);
		entryIndexById.set(entry.id, entry.index);
	}

	private function registerPage(page:TextureBookPage):Void
	{
		pages.set(page.id, page);
		page.__setIndex(pageIds.length);
		pageIds.push(page.id);
		pageIndexById.set(page.id, page.index);
	}

	private function reindexEntries():Void
	{
		for (index in 0...entryIds.length)
		{
			var id = entryIds[index];
			entryIndexById.set(id, index);
			var entry = entries.get(id);
			if (entry != null) entry.__setIndex(index);
		}
	}

	private function reindexPages():Void
	{
		for (index in 0...pageIds.length)
		{
			var id = pageIds[index];
			pageIndexById.set(id, index);
			var page = pages.get(id);
			if (page != null) page.__setIndex(index);
		}
	}

	private function unregisterEntry(entry:TextureBookEntry, dispatchRemoval:Bool = false):Void
	{
		if (entry == null || !entries.exists(entry.id)) return;
		var page = entry.page;
		entries.remove(entry.id);
		if (entry.index >= 0 && entry.index < entryIds.length)
		{
			entryIds.splice(entry.index, 1);
		}
		entryIndexById.remove(entry.id);
		if (dispatchRemoval)
		{
			dispatchChange(TextureResourceChangeType.ENTRY_REMOVED, page, entry);
		}
		reindexEntries();
		entry.__detach();
	}

	private function unregisterPage(page:TextureBookPage, releaseLayer:Bool = true):Void
	{
		if (page == null || !pages.exists(page.id)) return;
		pages.remove(page.id);
		if (page.index >= 0 && page.index < pageIds.length)
		{
			pageIds.splice(page.index, 1);
		}
		pageIndexById.remove(page.id);
		if (page.layer >= 0 && releaseLayer) releaseLayerOf(page);
		reindexPages();
	}

	private function openFamily():TextureArrayLayerAllocator
	{
		familiesMade++;
		var allocator = new TextureArrayLayerAllocator(familiesMade > 1 ? familyId + "#" + familiesMade : familyId, options.resolveLayersPerFamily());
		familyAllocators.push(allocator);
		return allocator;
	}

	/** The fullest family that has room for a page, so that others empty; a new one where none has. */
	private function findFamilyWithRoom():TextureArrayLayerAllocator
	{
		var best:TextureArrayLayerAllocator = null, closing:TextureArrayLayerAllocator = null;
		for (allocator in familyAllocators)
		{
			if (!allocator.hasRoom) continue;
			if (allocator.family == closingFamily) closing = allocator;
			else if (best == null || allocator.activeLayerCount > best.activeLayerCount) best = allocator;
		}
		return best != null ? best : closing != null ? closing : openFamily();
	}

	/** The family with the fewest pages, if they fit in the others, or null. */
	private function findFamilyToEmpty():TextureArrayFamily
	{
		if (familyAllocators.length < 2) return null;
		var least = familyAllocators[0], room = 0;
		for (allocator in familyAllocators)
		{
			room += allocator.family.capacity - allocator.activeLayerCount;
			if (allocator.activeLayerCount < least.activeLayerCount) least = allocator;
		}
		room -= least.family.capacity - least.activeLayerCount;
		return least.activeLayerCount <= room ? least.family : null;
	}

	private function countPagesIn(family:TextureArrayFamily):Int
	{
		for (allocator in familyAllocators) if (allocator.family == family) return allocator.activeLayerCount;
		return 0;
	}

	/** Has a page that was packed anew be its new texture, on the same layer. */
	@:allow(gx.textures.TextureTree)
	private function __replacePageTexture(pageId:String, texture:Texture):Void
	{
		var page = pages.get(pageId);
		if (page == null) return;
		page.__setTexture(texture);
		if (page.entry != null) page.entry.__setTexture(texture);
		if (page.family != null) texture.assignArrayFamily(page.family, page.layer);
	}

	private function releaseLayerOf(page:TextureBookPage):Void
	{
		for (allocator in familyAllocators)
		{
			if (allocator.family != page.family) continue;
			allocator.release(page.layer);
			// Its room on the graphics card is given back with its last page
			if (allocator.activeLayerCount == 0 && familyAllocators.length > 1)
			{
				familyAllocators.remove(allocator);
				allocator.retire();
				family = familyAllocators[0].family;
			}
			return;
		}
	}

	private function validateCompatiblePageTexture(texture:Texture, pageId:String):Void
	{
		if (texture == null) throw new ArgumentError("TextureBook page `" + pageId + "` requires a root texture.");
		if (!isCompatibleScale(texture))
		{
			throw new ArgumentError("TextureBook page `" + pageId + "` has scale " + texture.scale + " but the book requires " + options.scale + ".");
		}
		if (texture.nativeWidth != options.pageWidth || texture.nativeHeight != options.pageHeight)
		{
			throw new ArgumentError("TextureBook page `" + pageId + "` must be exactly " + options.pageWidth + "x" + options.pageHeight + " native pixels.");
		}
	}

	private function validateUniqueEntryId(id:String):Void
	{
		if (id == null || id.length == 0) throw new ArgumentError("TextureBook entry id must not be empty.");
		if (entries.exists(id)) throw new ArgumentError("TextureBook already contains an entry named `" + id + "`.");
	}

	private function validateUniquePageId(id:String):Void
	{
		if (id == null || id.length == 0) throw new ArgumentError("TextureBook page id must not be empty.");
		if (pages.exists(id)) throw new ArgumentError("TextureBook already contains a page named `" + id + "`.");
	}
}
