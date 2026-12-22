package gx.textures;

import haxe.io.Path;
import gx.assets.AssetManager;
import gx.assets._internal.LoadCallback;
import gx.display.BitmapData;
import gx.errors.ArgumentError;
import gx.errors.StateError;
import gx.events.Event;
import gx.events.EventDispatcher;
import gx.events.TextureTreeEvent;
import gx.runtime.GraphaxeRuntime;
import gx.textures._internal.TextureBookSupport;
import gx.textures._internal.TextureTreeTidier;

/**
 * Higher-level texture data structure layered over one or more backing {@link TextureBook}s.
 *
 * A `TextureTree` keeps the atlas/entry registry, aliases, and page hierarchy while delegating
 * compatible page batching and texture-array ownership to one or more internal `TextureBook`s.
 * Fixed compile-time atlases, whole-page textures, and managed runtime-packed entries can all join
 * the same tree, while each backing book remains free to enforce its own page-size, scale, and
 * batching contract. Direct-overflow pages that fall outside any shared page domain remain
 * tree-local exceptions.
 */
class TextureTree extends EventDispatcher
{
	/** Canonical id of the default backing book created from `TextureTreeOptions`. */
	public static inline var DEFAULT_BOOK_ID:String = "default";

	private static var nextTempAtlasId:Int = 0;
	private static var nextTempBitmapId:Int = 0;
	private static var nextTempTextureId:Int = 0;

	private var assetManager:AssetManager;
	private var aliasEntryIdsById:Map<String, String>;
	private var aliasIds:Array<String>;
	private var bookIds:Array<String>;
	private var books:Map<String, TextureBook>;
	private var disposed:Bool = false;
	private var entries:Map<String, TextureTreeEntry>;
	private var entryIdsByLocalPageKey:Map<String, String>;
	/** In the order of their indices. Where one was removed there is null until somebody asks for an index (`settleIndices`). */
	private var entryIds:Array<String>;
	private var removedIds:Int = 0;
	private var entryIdsByPageId:Map<String, Array<String>>;
	private var localPageIds:Array<String>;
	private var localPageIndexById:Map<String, Int>;
	private var nextManagedOverflowPageId:Int = 0;
	private var nextManagedPackedPageId:Int = 0;
	private var pages:Map<String, TextureTreePage>;
	/** Another number each time an entry comes, goes or is let go of. */
	private var arrangement:Int = 0;
	private var tidier:TextureTreeTidier;
	private var runtime:GraphaxeRuntime;

	public var advancedSupported(get, never):Bool;
	public var contentRevision(default, null):Int = 0;
	/** Array family of the default book's pages, or `null` when arrays are not active. It can have more: see `TextureBook.family`. */
	public var family(get, never):TextureArrayFamily;
	public var layoutRevision(default, null):Int = 0;
	public var options(default, null):TextureTreeOptions;
	/**
	 * How full the managed pages are, taken together: `1` when pictures, each with its padding, take all of them, and `0`
	 * when there are none. Two pages at `0.4` would nearly fit on one; {@link compact} or larger pages may help.
	 */
	public var occupancy(get, never):Float;
	public var pageCount(get, never):Int;
	public var requestedMode(default, null):TextureBatchMode;
	public var resolvedMode(default, null):TextureBatchMode;
	public var textureCount(get, never):Int;

	/** Creates a new texture tree with one default backing book. */
	public function new(?assetManager:AssetManager, ?options:TextureTreeOptions, ?runtime:GraphaxeRuntime)
	{
		super();
		this.assetManager = assetManager;
		this.options = options != null ? options.clone() : new TextureTreeOptions();
		this.runtime = runtime;
		this.books = new Map();
		this.bookIds = [];
		this.aliasEntryIdsById = new Map();
		this.aliasIds = [];
		this.entries = new Map();
		this.entryIdsByLocalPageKey = new Map();
		this.entryIds = [];
		this.entryIdsByPageId = new Map();
		this.localPageIds = [];
		this.localPageIndexById = new Map();
		this.pages = new Map();
		registerBook(DEFAULT_BOOK_ID, createBook(buildTextureBookOptions(this.options)));
		var defaultBook = getDefaultBook();
		this.requestedMode = defaultBook.requestedMode;
		this.resolvedMode = defaultBook.resolvedMode;
	}

	/** Adds an additional named backing book to this tree. */
	public function addBook(bookId:String, ?options:TextureBookOptions):Void
	{
		ensureActive();
		validateUniqueBookId(bookId);
		registerBook(bookId, createBook(options != null ? options : buildTextureBookOptions(this.options)));
		reindexPages();
	}

	/** Registers an atlas page into the tree's default book. */
	public function addAtlas(pageId:String, atlas:TextureAtlas, ?entryPrefix:String, ownsAsset:Bool = false):TextureTreePage
	{
		return addAtlasToBook(DEFAULT_BOOK_ID, pageId, atlas, entryPrefix, ownsAsset);
	}

	/** Registers an atlas page into a specific named backing book. */
	public function addAtlasToBook(bookId:String, pageId:String, atlas:TextureAtlas, ?entryPrefix:String, ownsAsset:Bool = false):TextureTreePage
	{
		ensureActive();
		ensureAllowsFixedPages();
		if (atlas == null) throw new ArgumentError("TextureTree.addAtlas requires a TextureAtlas.");
		validateUniquePageId(pageId);
		var book = requireBook(bookId, "addAtlasToBook");
		validateCompatiblePageTextureForBook(atlas.texture, pageId, book);
		// Before anything is in the tree
		var prefix = resolveEntryPrefix(pageId, entryPrefix);
		for (name in atlas.getNames()) validateUniqueEntryId(prefix + name);

		var bookPage = book.addTexturePage(pageId, atlas.texture, pageId, false);
		var page = new TextureTreePage(this, pageId, bookPage.texture, atlas, bookPage.layer, false, ownsAsset);
		registerPage(page, bookPage, bookId);
		registerAtlasEntries(page, entryPrefix);
		contentRevision++;
		layoutRevision++;
		dispatchChange(TextureResourceChangeType.PAGE_ADDED, page, null);
		return page;
	}

	public function addBitmapData(id:String, bitmapData:BitmapData):Texture
	{
		ensureActive();
		ensureAllowsManagedPages();
		validateUniqueEntryId(id);
		if (bitmapData == null) throw new ArgumentError("TextureTree.addBitmapData requires BitmapData.");
		if (bitmapData.width <= 0 || bitmapData.height <= 0)
		{
			throw new ArgumentError("TextureTree bitmap data must have positive dimensions.");
		}

		if (fitsManagedPage(bitmapData.width, bitmapData.height))
		{
			var page = ensureManagedRuntimePage(bitmapData.width, bitmapData.height);
			var pageWasNew = page.entryCount == 0;
			var atlas:DynamicTextureAtlas = cast page.atlas;
			var texture:Texture = null;
			try texture = atlas.addBitmapData(id, bitmapData) catch (error:Dynamic)
			{
				dropIfNothingCame(page);
				throw error;
			}
			registerManagedEntry(id, texture, page, pageWasNew);
			return texture;
		}

		if (!options.allowDirectOverflow)
		{
			throw new ArgumentError("TextureTree entry does not fit the configured page size.");
		}

		var overflowTexture = bitmapData.toTexture(new TextureOptions(options.scale, false, bitmapData.premultipliedAlpha));
		var caught:Dynamic = null;
		try
		{
			registerManagedOverflowEntry(id, overflowTexture, true);
		}
		catch (error:Dynamic)
		{
			caught = error;
		}
		if (caught != null)
		{
			overflowTexture.dispose();
			throw caught;
		}
		return getTexture(id);
	}

	/** Raw CPU RGBA packing, preserving the configured page alpha representation. */
	public function addPixels(id:String,width:Int,height:Int,bytes:haxe.io.Bytes,premultipliedAlpha:Bool):Texture {
		ensureActive(); ensureAllowsManagedPages(); validateUniqueEntryId(id);
		if(width<=0 || height<=0 || bytes==null || bytes.length!=width*height*4 || premultipliedAlpha!=options.premultipliedAlpha
			|| options.resolveBuildMode(runtime)!=CPU || !fitsManagedPage(width,height))
			throw new ArgumentError("TextureTree raw packing requires fitting CPU RGBA data with matching alpha.");
		var page=ensureManagedRuntimePage(width,height), pageWasNew=page.entryCount==0;
		var atlas:DynamicTextureAtlas=cast page.atlas, packed:Texture=null;
		try packed=atlas.addPixels(id,width,height,bytes,premultipliedAlpha) catch(error:Dynamic) { dropIfNothingCame(page); throw error; }
		registerManagedEntry(id,packed,page,pageWasNew); return packed;
	}
	/** Incremental CPU entry construction. Entries/pages remain caller-unpublished until complete. */
	public function beginPixels(id:String,width:Int,height:Int,bytes:haxe.io.Bytes,premultipliedAlpha:Bool):TextureAtlasPixelPreparation {
		ensureActive();ensureAllowsManagedPages();validateUniqueEntryId(id);
		if(width<=0 || height<=0 || bytes==null || bytes.length!=width*height*4 || premultipliedAlpha!=options.premultipliedAlpha
			|| options.resolveBuildMode(runtime)!=CPU || !fitsManagedPage(width,height))
			throw new ArgumentError("TextureTree incremental packing requires fitting CPU RGBA data with matching alpha.");
		var page=ensureManagedRuntimePage(width,height),pageWasNew=page.entryCount==0;
		var atlas:DynamicTextureAtlas=cast page.atlas,plan:TextureAtlasPixelPreparation=null;
		try plan=atlas.beginPixels(id,width,height,bytes,premultipliedAlpha) catch(error:Dynamic) { dropIfNothingCame(page); throw error; }
		registerManagedEntry(id,plan.texture,page,pageWasNew);return plan;
	}
	public function updatePixels(id:String,width:Int,height:Int,bytes:haxe.io.Bytes,premultipliedAlpha:Bool):Void {
		ensureActive(); var entry=getEntry(id);
		if(entry==null || !entry.managed || entry.page==null || !Std.isOfType(entry.page.atlas,DynamicTextureAtlas))
			throw new ArgumentError("TextureTree raw updates require a managed packed entry.");
		var atlas:DynamicTextureAtlas=cast entry.page.atlas;
		atlas.updatePixels(entry.sourceName,width,height,bytes,premultipliedAlpha);
		contentRevision++; dispatchChange(TextureResourceChangeType.PAGE_UPDATED,entry.page,entry);
	}
	/** Pins an entry and its page placement. Release the lease before destructive tree operations. */
	public function retain(id:String):TextureTreeLease
	{
		ensureActive();
		var entry = getEntry(id);
		if (entry == null) throw new ArgumentError("TextureTree.retain requires an existing entry.");
		entry.__retain();
		return new TextureTreeLease(entry);
	}

	/** Validates the managed CPU destination used by live glyph pages. No fallback or resampling. */
	public function validateBitmapUpdates():Void
	{
		ensureActive();
		ensureAllowsManagedPages();
		if (options.resolveBuildMode(runtime) != CPU)
			throw new StateError("Live bitmap entries require a CPU-backed TextureTree.");
	}

	/** Updates a packed same-sized bitmap entry in place, including retained entries. */
	public function updateBitmapData(id:String, bitmapData:BitmapData):Texture
	{
		return updateBitmapDataRegion(id,bitmapData,bitmapData != null ? bitmapData.rect : null);
	}

	/** Coalesced entry-local pixel update, including retained entries. Coordinates are native pixels. */
	public function updateBitmapDataRegion(id:String, bitmapData:BitmapData, dirty:gx.math.Rectangle):Texture
	{
		validateBitmapUpdates();
		var entry = getEntry(id);
		if (entry == null || !entry.managed || entry.page == null || !Std.isOfType(entry.page.atlas, DynamicTextureAtlas))
			throw new ArgumentError("TextureTree.updateBitmapData requires a packed managed entry.");
		var atlas:DynamicTextureAtlas = cast entry.page.atlas;
		atlas.updateBitmapDataRegion(entry.sourceName, bitmapData,dirty);
		contentRevision++;
		dispatchChange(TextureResourceChangeType.PAGE_UPDATED, entry.page, entry);
		return entry.texture;
	}

	/**
	 * Packs a texture's pixels into the tree's managed pages, where they batch with everything else in it. A cropped
	 * texture takes the space it is cropped to, a view into a sheet takes only its part, and a second id for pixels already
	 * packed (a mirror image, say) shares their space.
	 *
	 * @param id Id of the new entry.
	 * @param texture Texture to copy. It stays the caller's: the tree doesn't keep or dispose it.
	 * @return The packed texture.
	 */
	public function addTexture(id:String, texture:Texture):Texture
	{
		ensureActive();
		ensureAllowsManagedPages();
		validateUniqueEntryId(id);
		if (texture == null) throw new ArgumentError("TextureTree.addTexture requires a Texture.");
		if (!isCompatibleScale(texture))
		{
			throw new ArgumentError("TextureTree managed texture `" + id + "` has scale " + texture.scale + " but the book requires " + options.scale + ".");
		}

		if (texture.data != null && texture.data.isCompressed())
		{
			return addManagedOverflowTexture(id, texture);
		}

		if (texture.data == null || texture.region == null) throw new ArgumentError("TextureTree.addTexture requires a live texture.");
		var width = Std.int(Math.ceil(texture.region.width * options.scale));
		var height = Std.int(Math.ceil(texture.region.height * options.scale));
		if (fitsManagedPage(width, height))
		{
			var page = findManagedPageHolding(texture);
			if (page == null) page = ensureManagedRuntimePage(width, height);
			var pageWasNew = page.entryCount == 0;
			var atlas:DynamicTextureAtlas = cast page.atlas;
			var packed:Texture = null;
			try packed = atlas.addTexture(id, texture) catch (error:Dynamic)
			{
				dropIfNothingCame(page);
				throw error;
			}
			registerManagedEntry(id, packed, page, pageWasNew);
			return packed;
		}

		return addManagedOverflowTexture(id, texture);
	}

	/** Registers a whole texture page into the tree's default book. */
	public function addTexturePage(pageId:String, texture:Texture, ?entryId:String, ownsAsset:Bool = false):TextureTreePage
	{
		return addTexturePageToBook(DEFAULT_BOOK_ID, pageId, texture, entryId, ownsAsset);
	}

	/** Registers a whole texture page into a specific named backing book. */
	public function addTexturePageToBook(bookId:String, pageId:String, texture:Texture, ?entryId:String, ownsAsset:Bool = false):TextureTreePage
	{
		ensureActive();
		ensureAllowsFixedPages();
		if (texture == null) throw new ArgumentError("TextureTree.addTexturePage requires a Texture.");
		validateUniquePageId(pageId);
		var book = requireBook(bookId, "addTexturePageToBook");
		validateCompatiblePageTextureForBook(texture, pageId, book);
		var resolvedEntryId = entryId != null ? entryId : pageId;
		validateUniqueEntryId(resolvedEntryId);

		var bookPage = book.addTexturePage(pageId, texture, pageId, false);
		var page = new TextureTreePage(this, pageId, bookPage.texture, null, bookPage.layer, false, ownsAsset);
		registerPage(page, bookPage, bookId);
		registerEntry(new TextureTreeEntry(this, resolvedEntryId, texture, page, null, false));
		contentRevision++;
		layoutRevision++;
		dispatchChange(TextureResourceChangeType.PAGE_ADDED, page, null);
		return page;
	}

	public function clear():Void
	{
		ensureActive();
		ensureNoRetainedEntries(false);
		clearManagedInternal();
		clearFixedInternal();
		contentRevision++;
		layoutRevision++;
		dispatchChange(TextureResourceChangeType.CLEARED, null, null);
	}

	public function clearManaged():Void
	{
		ensureActive();
		ensureNoRetainedEntries(true);
		clearManagedInternal();
		contentRevision++;
		layoutRevision++;
		dispatchChange(TextureResourceChangeType.CLEARED, null, null);
	}

	public function dispose():Void
	{
		if (disposed) return;
		clear();
		if (books != null)
		{
			for (bookId in bookIds.copy())
			{
				var book = books.get(bookId);
				if (book != null) book.dispose();
			}
			books = null;
		}
		bookIds = null;
		aliasEntryIdsById = null;
		aliasIds = null;
		pages = null;
		entries = null;
		entryIdsByLocalPageKey = null;
		localPageIds = null;
		entryIds = null;
		localPageIndexById = null;
		entryIdsByPageId = null;
		assetManager = null;
		runtime = null;
		disposed = true;
	}

	public function getEntry(id:String):TextureTreeEntry
	{
		ensureActive();
		var resolvedId = resolveEntryId(id);
		return resolvedId != null ? entries.get(resolvedId) : null;
	}

	public function getEntryAt(index:Int):TextureTreeEntry
	{
		ensureActive();
		return getEntry(getEntryIdAt(index));
	}

	public function getEntryIdAt(index:Int):String
	{
		ensureActive();
		settleIndices();
		return index >= 0 && index < entryIds.length ? entryIds[index] : null;
	}

	public function getEntryIds():Array<String>
	{
		ensureActive();
		settleIndices();
		return entryIds.copy();
	}

	public function getEntryIndex(id:String):Int
	{
		ensureActive();
		var resolvedId = resolveEntryId(id), entry = resolvedId != null ? entries.get(resolvedId) : null;
		return entry != null ? entry.index : -1;
	}

	public function getAliasEntryId(alias:String):String
	{
		ensureActive();
		return alias != null ? aliasEntryIdsById.get(alias) : null;
	}

	public function getAliasIds():Array<String>
	{
		ensureActive();
		return aliasIds.copy();
	}

	public function getAtlas(pageId:String):TextureAtlas
	{
		ensureActive();
		var page = getPage(pageId);
		return page != null ? page.atlas : null;
	}

	public function getPage(id:String):TextureTreePage
	{
		ensureActive();
		return id != null ? pages.get(id) : null;
	}

	public function getPageAt(index:Int):TextureTreePage
	{
		ensureActive();
		return getPage(getPageIdAt(index));
	}

	public function getPageIdAt(index:Int):String
	{
		ensureActive();
		if (index < 0) return null;
		for (bookId in bookIds)
		{
			var book = books.get(bookId);
			var bookPageCount = book != null ? book.pageCount : 0;
			if (index < bookPageCount)
			{
				return book.getPageIdAt(index);
			}
			index -= bookPageCount;
		}
		return index >= 0 && index < localPageIds.length ? localPageIds[index] : null;
	}

	public function getPageIds():Array<String>
	{
		ensureActive();
		return getRegisteredPageIds();
	}

	public function getPageIndex(id:String):Int
	{
		ensureActive();
		if (id == null) return -1;
		var page = pages.get(id);
		if (page == null) return -1;
		return page.index;
	}

	public function getTexture(id:String):Texture
	{
		ensureActive();
		var resolvedId = resolveEntryId(id);
		var entry = resolvedId != null ? entries.get(resolvedId) : null;
		return entry != null ? entry.texture : null;
	}

	public function getPageEntry(pageId:String, sourceName:String = null):TextureTreeEntry
	{
		ensureActive();
		if (pageId == null || !pages.exists(pageId)) return null;
		var key = buildLocalPageEntryKey(pageId, sourceName);
		var entryId = entryIdsByLocalPageKey.get(key);
		return entryId != null ? entries.get(entryId) : null;
	}

	public function getPageTexture(pageId:String, sourceName:String = null):Texture
	{
		ensureActive();
		var page = getPage(pageId);
		if (page == null) return null;
		if (sourceName == null || sourceName.length == 0) return page.getTexture();
		var entry = getPageEntry(pageId, sourceName);
		return entry != null ? entry.texture : null;
	}

	public function hasPage(id:String):Bool
	{
		ensureActive();
		return id != null && pages.exists(id);
	}

	public function hasAlias(alias:String):Bool
	{
		ensureActive();
		return alias != null && aliasEntryIdsById.exists(alias);
	}

	public function hasAtlas(pageId:String):Bool
	{
		ensureActive();
		var page = getPage(pageId);
		return page != null && page.atlas != null;
	}

	public function hasTexture(id:String):Bool
	{
		ensureActive();
		var resolvedId = resolveEntryId(id);
		return resolvedId != null && entries.exists(resolvedId);
	}

	public function hasPageTexture(pageId:String, sourceName:String = null):Bool
	{
		ensureActive();
		return getPageTexture(pageId, sourceName) != null;
	}

	public function clearAliases():Void
	{
		ensureActive();
		aliasEntryIdsById = new Map();
		aliasIds = [];
	}

	/** Returns the ids of all backing books currently managed by this tree. */
	public function getBookIds():Array<String>
	{
		ensureActive();
		return bookIds.copy();
	}

	/** @return `true` when a backing book with the given id is registered. */
	public function hasBook(bookId:String):Bool
	{
		ensureActive();
		return bookId != null && books.exists(bookId);
	}

	public function compact(?page:Dynamic):Bool
	{
		ensureActive();
		if (page == null)
		{
			var changed = false;
			for (pageId in getRegisteredPageIds())
			{
				var candidate = pages.get(pageId);
				if (compactManagedPage(candidate))
				{
					changed = true;
				}
			}
			return changed;
		}

		var resolvedPage = resolvePageArgument(page);
		return compactManagedPage(resolvedPage);
	}

	public function evict(id:String, compact:Bool = false):Bool
	{
		ensureActive();
		var entry = getEntry(id);
		if (entry == null) return false;
		if (!entry.managed)
		{
			throw new StateError("TextureTree.evict only supports managed entries.");
		}
		if (entry.retainCount > 0) return false;

		var page = entry.page;
		// An unrelated eviction must not implicitly repack another client's retained UVs.
		if (pageHasRetainedEntries(page)) compact = false;
		if (page == null)
		{
			unregisterEntry(entry, true);
			contentRevision++;
			return true;
		}

		if (page.atlas != null && Std.isOfType(page.atlas, DynamicTextureAtlas) && entry.sourceName != null)
		{
			var atlas:DynamicTextureAtlas = cast page.atlas;
			if (compact && tidier != null) tidier.release(page);
			if (!atlas.evict(entry.sourceName, compact))
			{
				return false;
			}
		}

		unregisterEntry(entry, true);
		contentRevision++;

		if (page.entryCount <= 0)
		{
			dropManagedPage(page);
			return true;
		}

		if (compact)
		{
			rebindPageEntries(page);
		}
		dispatchChange(TextureResourceChangeType.PAGE_UPDATED, page, null);
		return true;
	}

	/**
	 * Has the managed pages take less memory, a little at a time: it empties the emptiest page into the others and drops it,
	 * over as many calls as that takes. Call it once a frame, before drawing, while the game has time to spare.
	 *
	 * It begins once nothing has come or gone for a second, and where the others keep room for half a page more, so that it
	 * doesn't empty a page that is needed again at the next step: see `TextureTreeOptions.tidyRestSeconds` and `tidySpareRoom`.
	 * On a loading screen, set both to `0` and call it until it returns `false`.
	 *
	 * An entry that is moved keeps its `Texture`, which is drawn from its new page from then on, as is any texture cut from
	 * it. The tree dispatches `ENTRY_MOVED` for it. Images, sprites, tile maps, mesh batches and particles follow by
	 * themselves; a mesh that reads `u1` to `v2` of a texture itself has to read them again. An entry that is retained is
	 * never moved, nor is any other on its page.
	 *
	 * Only pages that are built in memory (`DynamicTextureAtlasBuildMode.CPU`, the default) are tidied.
	 *
	 * @param maxMilliseconds How long it may take. It finishes the step it is at, which takes a few hundredths of a
	 * millisecond, or a few tenths where it has to make a page.
	 * @param maxBytes How many bytes of pictures it may copy, which is also how many more are sent to the graphics card. It
	 * copies one row of a picture at least, and with `0` nothing.
	 * @return Whether there may be more to do now. While it is `false` a call costs nothing.
	 */
	public function tidy(maxMilliseconds:Float = 0.35, maxBytes:Int = 262144):Bool
	{
		ensureActive();
		if (!(maxMilliseconds >= 0.0) || maxBytes < 0) throw new ArgumentError("TextureTree.tidy requires a time and a byte limit that aren't negative.");
		if (!options.allowsManagedPages() || options.resolveBuildMode(runtime) != CPU) return false;
		if (tidier == null) tidier = new TextureTreeTidier(this);
		return tidier.advance(maxMilliseconds, maxBytes);
	}

	public function registerAlias(alias:String, entryId:String):Void
	{
		ensureActive();
		validateAliasId(alias);
		var resolvedEntryId = resolveEntryId(entryId);
		if (resolvedEntryId == null || !entries.exists(resolvedEntryId))
		{
			throw new ArgumentError("TextureTree alias `" + alias + "` targets unknown entry `" + entryId + "`.");
		}
		if (!aliasEntryIdsById.exists(alias))
		{
			aliasIds.push(alias);
		}
		aliasEntryIdsById.set(alias, resolvedEntryId);
	}

	public function registerPageAlias(alias:String, pageId:String, sourceName:String = null):Void
	{
		ensureActive();
		var entry = getPageEntry(pageId, sourceName);
		if (entry == null)
		{
			var label = sourceName != null && sourceName.length > 0 ? pageId + "/" + sourceName : pageId;
			throw new ArgumentError("TextureTree alias `" + alias + "` cannot resolve page entry `" + label + "`.");
		}
		registerAlias(alias, entry.id);
	}

	public function removeAlias(alias:String):Void
	{
		ensureActive();
		if (alias == null || !aliasEntryIdsById.exists(alias)) return;
		aliasEntryIdsById.remove(alias);
		aliasIds.remove(alias);
	}

	/** Loads an atlas page into the tree's default book. */
	public function loadAtlas(pageId:String, texturePath:String, xmlPath:String, onComplete:TextureTreePage->Void, ?onError:Dynamic->Void, ?entryPrefix:String,
			ownsAsset:Bool = true):Void
	{
		loadAtlasToBook(DEFAULT_BOOK_ID, pageId, texturePath, xmlPath, onComplete, onError, entryPrefix, ownsAsset);
	}

	/** Loads an atlas page into a specific named backing book. */
	public function loadAtlasToBook(bookId:String, pageId:String, texturePath:String, xmlPath:String, onComplete:TextureTreePage->Void, ?onError:Dynamic->Void,
			?entryPrefix:String, ownsAsset:Bool = true):Void
	{
		ensureActive();
		var book = requireBook(bookId, "loadAtlasToBook");
		var fail = onError != null ? onError : function(_:Dynamic) {};
		// Whoever is told of it may throw. By then it is in use, so it is told outside of what lets go of it
		var told = LoadCallback.guard(onComplete, onError);
		// What arrives once this is disposed still has to be let go of, and is told as a failure
		var assets = assetManager;
		if (assets != null)
		{
			if (TextureBookSupport.isCompressedTexturePath(texturePath))
			{
				var tempTextureName = buildTempTextureName(pageId + "@atlas");
				var tempXmlName = buildTempAtlasName(pageId) + "@xml";
				var pendingTexture:Texture = null;
				var pendingXml:String = null;
				var failed = false;
				var cleanup = function(disposeTexture:Bool)
				{
					assets.removeText(tempXmlName);
					if (disposeTexture && pendingTexture != null)
					{
						pendingTexture.dispose();
						pendingTexture = null;
					}
				};
				// Once, whichever of the two files it was
				var failOnce = function(error:Dynamic)
				{
					cleanup(true);
					if (failed) return;
					failed = true;
					fail(error);
				};
				var maybeComplete = function()
				{
					if (failed) cleanup(true);
					if (pendingTexture == null || pendingXml == null) return;
					var page:TextureTreePage;
					try
					{
						page = addAtlasToBook(bookId, pageId, TextureAtlas.fromXml(pendingTexture, pendingXml), entryPrefix, ownsAsset);
					}
					catch (error:Dynamic)
					{
						failOnce(error);
						return;
					}
					pendingTexture = null;
					cleanup(false);
					told(page);
				};

				loadCompressedTexturePath(texturePath, tempTextureName, book.options.scale, function(texture)
				{
					pendingTexture = texture;
					maybeComplete();
				}, failOnce);

				assets.fetchText(tempXmlName, xmlPath, function(text)
				{
					pendingXml = text;
					maybeComplete();
				}, failOnce);
				return;
			}

			var tempName = buildTempAtlasName(pageId);
			assets.fetchTextureAtlas(tempName, texturePath, xmlPath, function(atlas)
			{
				var page:TextureTreePage;
				try
				{
					page = addAtlasToBook(bookId, pageId, atlas, entryPrefix, ownsAsset);
				}
				catch (error:Dynamic)
				{
					cleanupTempAtlas(assets, tempName, true);
					fail(error);
					return;
				}
				cleanupTempAtlas(assets, tempName, false);
				told(page);
			}, function(error:Dynamic)
			{
				cleanupTempAtlas(assets, tempName, true);
				fail(error);
			}, null, -1);
			return;
		}

		#if sys
		if (TextureBookSupport.isCompressedTexturePath(texturePath))
		{
			var tempName = buildTempTextureName(pageId + "@atlas");
			loadCompressedTexturePath(texturePath, tempName, book.options.scale, function(texture)
			{
				var page:TextureTreePage;
				try
				{
					var atlas = TextureAtlas.fromXml(texture, sys.io.File.getContent(xmlPath));
					page = addAtlasToBook(bookId, pageId, atlas, entryPrefix, ownsAsset);
				}
				catch (error:Dynamic)
				{
					texture.dispose();
					fail(error);
					return;
				}
				told(page);
			}, fail);
		}
		else
		{
			Texture.loadFromFile(texturePath, false, false, book.options.scale).onComplete(function(texture)
			{
				var page:TextureTreePage;
				try
				{
					var atlas = TextureAtlas.fromXml(texture, sys.io.File.getContent(xmlPath));
					page = addAtlasToBook(bookId, pageId, atlas, entryPrefix, ownsAsset);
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
		#else
		fail(new StateError("TextureTree.loadAtlas requires an AssetManager on this target."));
		#end
	}

	public function loadTexture(id:String, path:String, onComplete:Texture->Void, ?onError:Dynamic->Void):Void
	{
		ensureActive();
		if (path == null || path.length == 0)
		{
			throw new ArgumentError("TextureTree.loadTexture requires a non-empty path.");
		}
		var fail = onError != null ? onError : function(_:Dynamic) {};
		// Whoever is told of it may throw. By then it is in use, so it is told outside of what lets go of it
		var told = LoadCallback.guard(onComplete, onError);
		// What arrives once this is disposed still has to be let go of, and is told as a failure
		var assets = assetManager;
		if (TextureBookSupport.isCompressedTexturePath(path))
		{
			var tempName = buildTempTextureName(id);
			loadCompressedTexturePath(path, tempName, options.scale, function(texture)
			{
				var packed:Texture;
				try
				{
					packed = addTexture(id, texture);
				}
				catch (error:Dynamic)
				{
					texture.dispose();
					fail(error);
					return;
				}
				told(packed);
			}, fail);
			return;
		}

		if (assets != null)
		{
			var tempName = buildTempBitmapName(id);
			assets.fetchBitmapData(tempName, path, function(bitmapData)
			{
				var texture:Texture;
				try
				{
					texture = addBitmapData(id, bitmapData);
				}
				catch (error:Dynamic)
				{
					assets.removeBitmapData(tempName, true);
					fail(error);
					return;
				}
				assets.removeBitmapData(tempName, true);
				told(texture);
			}, function(error:Dynamic)
			{
				assets.removeBitmapData(tempName, true);
				fail(error);
			});
			return;
		}

		BitmapData.loadFromFile(path).onComplete(function(bitmapData)
		{
			var texture:Texture;
			try
			{
				texture = addBitmapData(id, bitmapData);
			}
			catch (error:Dynamic)
			{
				if (bitmapData != null) bitmapData.dispose();
				fail(error);
				return;
			}
			bitmapData.dispose();
			told(texture);
		}).onError(fail);
	}

	/** Loads a whole texture page into the tree's default book. */
	public function loadTexturePage(pageId:String, path:String, onComplete:TextureTreePage->Void, ?onError:Dynamic->Void, ?entryId:String, ownsAsset:Bool = true):Void
	{
		loadTexturePageToBook(DEFAULT_BOOK_ID, pageId, path, onComplete, onError, entryId, ownsAsset);
	}

	/** Loads a whole texture page into a specific named backing book. */
	public function loadTexturePageToBook(bookId:String, pageId:String, path:String, onComplete:TextureTreePage->Void, ?onError:Dynamic->Void, ?entryId:String,
			ownsAsset:Bool = true):Void
	{
		ensureActive();
		var book = requireBook(bookId, "loadTexturePageToBook");
		if (path == null || path.length == 0)
		{
			throw new ArgumentError("TextureTree.loadTexturePage requires a non-empty path.");
		}
		var fail = onError != null ? onError : function(_:Dynamic) {};
		// Whoever is told of it may throw. By then it is in use, so it is told outside of what lets go of it
		var told = LoadCallback.guard(onComplete, onError);
		// What arrives once this is disposed still has to be let go of, and is told as a failure
		var assets = assetManager;
		if (TextureBookSupport.isCompressedTexturePath(path))
		{
			var tempName = buildTempTextureName(pageId);
			loadCompressedTexturePath(path, tempName, book.options.scale, function(texture)
			{
				var page:TextureTreePage;
				try
				{
					page = addTexturePageToBook(bookId, pageId, texture, entryId, ownsAsset);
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
				var page:TextureTreePage;
				try
				{
					page = addTexturePageToBook(bookId, pageId, texture, entryId, ownsAsset);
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

		Texture.loadFromFile(path, false, false, book.options.scale).onComplete(function(texture)
		{
			var page:TextureTreePage;
			try
			{
				page = addTexturePageToBook(bookId, pageId, texture, entryId, ownsAsset);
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

	public function removePage(pageId:String, disposeAsset:Bool = false):Void
	{
		ensureActive();
		var page = pages.get(pageId);
		if (page == null) return;
		if (pageHasRetainedEntries(page)) throw new StateError("Release TextureTree page leases before removing a page.");
		if (page.managed)
		{
			throw new StateError("Managed TextureTree pages are owned by the tree. Use clearManaged() or clear().");
		}

		removeEntriesForPage(pageId, true);
		var wasBackedByBook = unregisterPage(page);
		if (!wasBackedByBook && page.texture != null && page.texture.data != null && page.texture.data.arrayFamily == family)
		{
			page.texture.clearArrayFamily();
		}
		var shouldDispose = disposeAsset || page.ownsAsset;
		if (shouldDispose)
		{
			if (page.atlas != null) page.atlas.dispose();
			else if (page.texture != null) page.texture.dispose();
		}
		contentRevision++;
		layoutRevision++;
		dispatchChange(TextureResourceChangeType.PAGE_REMOVED, page, null);
		page.__detach();
	}

	private function get_family():TextureArrayFamily
	{
		var defaultBook = getDefaultBook();
		return defaultBook != null ? defaultBook.family : null;
	}

	private function get_advancedSupported():Bool
	{
		var defaultBook = getDefaultBook();
		return defaultBook != null ? defaultBook.advancedSupported : options != null && options.supportsAdvanced(runtime);
	}

	private function get_occupancy():Float
	{
		var count = 0, taken = 0.0;
		for (page in pages)
		{
			if (!page.managed || page.atlas == null || !Std.isOfType(page.atlas, DynamicTextureAtlas)) continue;
			count++;
			taken += (cast page.atlas : DynamicTextureAtlas).occupancy;
		}
		return count > 0 ? taken / count : 0.0;
	}

	private function get_pageCount():Int
	{
		var count = localPageIds.length;
		for (bookId in bookIds)
		{
			var book = books.get(bookId);
			if (book != null) count += book.pageCount;
		}
		return count;
	}

	private function get_textureCount():Int
	{
		return entryIds.length - removedIds;
	}

	private static function buildDynamicTextureAtlasOptions(options:TextureTreeOptions):DynamicTextureAtlasOptions
	{
		var pageWidth = options != null ? options.pageWidth : 1024;
		var pageHeight = options != null ? options.pageHeight : pageWidth;
		var padding = options != null ? options.padding : 1;
		var scale = options != null ? options.scale : 1.0;
		var buildMode = options != null ? options.buildMode : DynamicTextureAtlasBuildMode.CPU;
		var result = new DynamicTextureAtlasOptions(pageWidth, pageHeight, padding, scale, buildMode);
		result.premultipliedAlpha=options != null && options.premultipliedAlpha; return result;
	}

	private static function buildTextureBookOptions(options:TextureTreeOptions):TextureBookOptions
	{
		var pageWidth = options != null ? options.pageWidth : 1024;
		var pageHeight = options != null ? options.pageHeight : pageWidth;
		var scale = options != null ? options.scale : 1.0;
		var familyId = options != null ? options.familyId : null;
		var mode = options != null ? options.mode : TextureBatchMode.STANDARD;
		var result = new TextureBookOptions(pageWidth, pageHeight, scale, familyId, mode);
		if (options != null) result.layersPerFamily = options.layersPerFamily;
		return result;
	}

	private function createBook(options:TextureBookOptions):TextureBook
	{
		return new TextureBook(assetManager, options != null ? options.clone() : buildTextureBookOptions(this.options), runtime);
	}

	private static function buildTempAtlasName(id:String):String
	{
		var nextId = nextTempAtlasId++;
		var safeId = id != null ? id : "atlas";
		return "__textureTree/" + safeId + "/atlas/" + nextId;
	}

	private static function buildTempBitmapName(id:String):String
	{
		var nextId = nextTempBitmapId++;
		var safeId = id != null ? id : "texture";
		return "__textureTree/" + safeId + "/bitmap/" + nextId;
	}

	private static function buildTempTextureName(id:String):String
	{
		var nextId = nextTempTextureId++;
		var safeId = id != null ? id : "texture";
		return "__textureTree/" + safeId + "/texture/" + nextId;
	}

	private static function cleanupTempAtlas(assets:AssetManager, tempName:String, dispose:Bool):Void
	{
		assets.removeTextureAtlas(tempName, dispose);
		assets.removeTexture(tempName + "@texture", false);
		assets.removeText(tempName + "@xml");
	}

	private function loadCompressedTexturePath(path:String, tempName:String, scale:Float, onComplete:Texture->Void, onError:Dynamic->Void):Void
	{
		var assets = assetManager;
		var resolveTexture = function(bytes:haxe.io.Bytes)
		{
			var texture:Texture;
			try
			{
				texture = Texture.fromCompressedBytes(bytes, path, new TextureOptions(scale, false, false));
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
		onError(new StateError("TextureTree compressed texture loads require an AssetManager on this target."));
		#end
	}

	private function addManagedOverflowTexture(id:String, texture:Texture):Texture
	{
		if (!options.allowDirectOverflow)
		{
			throw new ArgumentError("TextureTree entry does not fit the configured page size.");
		}

		var ownedTexture:Texture = null;
		if (texture.data != null && texture.data.isCompressed())
		{
			if (!isWholeTextureView(texture))
			{
				throw new ArgumentError("TextureTree compressed overflow textures must use the full root texture.");
			}
			ownedTexture = TextureBookSupport.cloneWholeCompressedTexture(texture, "TextureTree");
		}
		else
		{
			var bitmapData = texture.toBitmapData(true);
			var bitmapError:Dynamic = null;
			try
			{
				ownedTexture = bitmapData.toTexture(new TextureOptions(texture.scale, false, bitmapData.premultipliedAlpha));
			}
			catch (error:Dynamic)
			{
				bitmapError = error;
			}
			bitmapData.dispose();
			if (bitmapError != null) throw bitmapError;
		}

		registerManagedOverflowEntry(id, ownedTexture, true);
		return getTexture(id);
	}

	private function clearFixedInternal():Void
	{
		var fixedPageIds = getRegisteredPageIds();
		for (pageId in fixedPageIds)
		{
			var page = pages.get(pageId);
			if (page == null || page.managed) continue;
			removeEntriesForPage(pageId);
			var wasBackedByBook = unregisterPage(page);
			if (!wasBackedByBook && page.texture != null && page.texture.data != null && page.texture.data.arrayFamily == family)
			{
				page.texture.clearArrayFamily();
			}
			if (page.ownsAsset)
			{
				if (page.atlas != null) page.atlas.dispose();
				else if (page.texture != null) page.texture.dispose();
			}
			page.__detach();
		}
	}

	private function clearManagedInternal():Void
	{
		settleIndices();
		var managedIds = entryIds.copy();
		for (entryId in managedIds)
		{
			var entry = entries.get(entryId);
			if (entry == null || !entry.managed) continue;
			unregisterEntry(entry);
		}

		var managedPageIds = getRegisteredPageIds();
		for (pageId in managedPageIds)
		{
			var page = pages.get(pageId);
			if (page == null || !page.managed) continue;
			var wasBackedByBook = unregisterPage(page);
			if (!wasBackedByBook && page.texture != null && page.texture.data != null && page.texture.data.arrayFamily == family)
			{
				page.texture.clearArrayFamily();
			}
			if (page.atlas != null) page.atlas.dispose();
			else if (page.texture != null) page.texture.dispose();
			page.__detach();
		}

		if (tidier != null) tidier.forget();
		nextManagedPackedPageId = 0;
		nextManagedOverflowPageId = 0;
	}

	/** A page that was made for a picture that couldn't be put on it. Nobody has been told of the page yet. */
	private function dropIfNothingCame(page:TextureTreePage):Void
	{
		if (page.entryCount == 0) dropManagedPage(page, false);
	}

	/** Drops a managed page that has no entries any more. */
	private function dropManagedPage(page:TextureTreePage, isKnown:Bool = true):Void
	{
		if (tidier != null) tidier.release(page);
		var wasBackedByBook = unregisterPage(page);
		if (!wasBackedByBook && page.texture != null && page.texture.data != null && page.texture.data.arrayFamily == family)
		{
			page.texture.clearArrayFamily();
		}
		if (page.atlas != null) page.atlas.dispose();
		else if (page.texture != null) page.texture.dispose();
		if (isKnown)
		{
			layoutRevision++;
			dispatchChange(TextureResourceChangeType.PAGE_REMOVED, page, null);
		}
		page.__detach();
	}

	/** Has the entries of these names, whose pixels are on `to` now, be there. */
	private function moveEntries(from:TextureTreePage, names:Array<String>, to:TextureTreePage):Void
	{
		var moved:Array<TextureTreeEntry> = [], pageWasNew = to.entryCount == 0;
		for (name in names)
		{
			var localKey = buildLocalPageEntryKey(from.id, name), entryId = entryIdsByLocalPageKey.get(localKey);
			var entry = entryId != null ? entries.get(entryId) : null;
			if (entry == null) continue;
			entryIdsByLocalPageKey.remove(localKey);
			entryIdsByLocalPageKey.set(buildLocalPageEntryKey(to.id, name), entryId);
			var left = entryIdsByPageId.get(from.id), joined = entryIdsByPageId.get(to.id);
			left.remove(entryId);
			if (left.length == 0) entryIdsByPageId.remove(from.id);
			if (joined == null) entryIdsByPageId.set(to.id, joined = []);
			joined.push(entryId);
			from.__setEntryCount(left.length);
			to.__setEntryCount(joined.length);
			entry.texture.__retarget(to.atlas.texture.data, to.atlas.getRegion(name), to.atlas.getRotation(name));
			entry.__setResolved(entry.texture, to, name);
			moved.push(entry);
		}
		if (moved.length == 0) return;
		contentRevision++;
		layoutRevision++;
		if (pageWasNew) dispatchChange(TextureResourceChangeType.PAGE_ADDED, to, null);
		for (entry in moved) if (entry.available) dispatchChange(TextureResourceChangeType.ENTRY_MOVED, to, entry);
	}

	@:allow(gx.textures.TextureTreeEntry)
	private function __onEntryRetained(entry:TextureTreeEntry):Void
	{
		if (tidier != null && tidier.page != null && entry.page == tidier.page) tidier.abandon();
	}

	@:allow(gx.textures.TextureTreeEntry)
	private function __onEntryReleased():Void
	{
		arrangement++;
	}

	private function createManagedRuntimePage():TextureTreePage
	{
		var pageId = "managed/page/" + nextManagedPackedPageId++;
		var atlas = new DynamicTextureAtlas(runtime, buildDynamicTextureAtlasOptions(options));
		var defaultBook = getDefaultBook();
		var bookPage = defaultBook.addTexturePage(pageId, atlas.texture, pageId, false);
		var page = new TextureTreePage(this, pageId, atlas.texture, atlas, bookPage.layer, true, true);
		registerPage(page, bookPage, DEFAULT_BOOK_ID);
		return page;
	}

	private function dispatchChange(changeType:TextureResourceChangeType, ?page:TextureTreePage, ?entry:TextureTreeEntry):Void
	{
		dispatchEvent(new TextureTreeEvent(this, changeType, page, entry));
	}

	private inline function ensureActive():Void
	{
		if (disposed) throw new StateError("TextureTree has been disposed.");
	}

	private inline function ensureAllowsFixedPages():Void
	{
		if (!options.allowsFixedPages())
		{
			throw new StateError("TextureTree policy does not allow fixed pages.");
		}
	}

	private inline function ensureAllowsManagedPages():Void
	{
		if (!options.allowsManagedPages())
		{
			throw new StateError("TextureTree policy does not allow managed pages.");
		}
	}

	private function ensureManagedRuntimePage(width:Int, height:Int):TextureTreePage
	{
		for (pageId in getRegisteredPageIds())
		{
			var page = pages.get(pageId);
			if (page == null || !page.managed || page.atlas == null || !Std.isOfType(page.atlas, DynamicTextureAtlas)) continue;
			var atlas:DynamicTextureAtlas = cast page.atlas;
			if ((tidier == null || page != tidier.page) && atlas.canFit(width, height)) return page;
		}
		if (tidier != null && tidier.page != null)
		{
			// The room it is emptying, or has taken for what is there, is better than another page
			tidier.abandon();
			return ensureManagedRuntimePage(width, height);
		}
		return createManagedRuntimePage();
	}

	/** The managed page that already has `texture`'s pixels, or null. */
	private function findManagedPageHolding(texture:Texture):TextureTreePage
	{
		for (page in pages)
		{
			if (!page.managed || page.atlas == null || !Std.isOfType(page.atlas, DynamicTextureAtlas)) continue;
			if ((cast page.atlas : DynamicTextureAtlas).holds(texture)) return page;
		}
		return null;
	}

	private function fitsManagedPage(width:Int, height:Int):Bool
	{
		var padding = options.padding * 2;
		return width + padding <= options.pageWidth && height + padding <= options.pageHeight;
	}

	private function compactManagedPage(page:TextureTreePage):Bool
	{
		if (pageHasRetainedEntries(page)) return false;
		if (page == null || !page.managed || page.atlas == null || !Std.isOfType(page.atlas, DynamicTextureAtlas))
		{
			return false;
		}

		if (tidier != null) tidier.release(page);
		var atlas:DynamicTextureAtlas = cast page.atlas;
		var changed = atlas.compact();
		if (!changed)
		{
			return false;
		}

		rebindPageEntries(page);
		arrangement++;
		contentRevision++;
		dispatchChange(TextureResourceChangeType.PAGE_UPDATED, page, null);
		return true;
	}

	private function pageHasRetainedEntries(page:TextureTreePage):Bool
	{
		if (page == null) return false;
		var ids = entryIdsByPageId.get(page.id);
		if (ids != null) for (id in ids) {
			var entry = entries.get(id);
			if (entry != null && entry.retainCount > 0) return true;
		}
		return false;
	}

	private function ensureNoRetainedEntries(managedOnly:Bool):Void
	{
		for (entry in entries) if (entry.retainCount > 0 && (!managedOnly || entry.managed))
			throw new StateError("Release TextureTree leases before clearing or disposing their entries.");
	}

	private static function buildLocalPageEntryKey(pageId:String, sourceName:String):String
	{
		var safePageId = pageId != null ? pageId : "";
		var safeSourceName = sourceName != null ? sourceName : "";
		return safePageId + "\u001F" + safeSourceName;
	}

	private function isCompatibleScale(texture:Texture):Bool
	{
		return texture != null && Math.abs(texture.scale - options.scale) <= 0.00001;
	}

	private function isWholeTextureView(texture:Texture):Bool
	{
		if (texture == null || texture.data == null || texture.region == null) return false;
		if (texture.rotated || texture.flipX || texture.flipY || texture.frame != null) return false;
		var scale = texture.scale > 0.0 ? texture.scale : 1.0;
		var fullWidth = texture.data.width / scale;
		var fullHeight = texture.data.height / scale;
		return Math.abs(texture.region.x) <= 0.00001
			&& Math.abs(texture.region.y) <= 0.00001
			&& Math.abs(texture.region.width - fullWidth) <= 0.00001
			&& Math.abs(texture.region.height - fullHeight) <= 0.00001;
	}

	private static function resolveEntryPrefix(pageId:String, entryPrefix:String):String
	{
		return entryPrefix != null ? entryPrefix : pageId + "/";
	}

	private function registerAtlasEntries(page:TextureTreePage, entryPrefix:String):Void
	{
		if (page == null || page.atlas == null) return;
		var prefix = resolveEntryPrefix(page.id, entryPrefix);
		for (name in page.atlas.getNames())
		{
			var entryId = prefix + name;
			registerEntry(new TextureTreeEntry(this, entryId, page.atlas.getTexture(name), page, name, false));
		}
	}

	private function registerEntry(entry:TextureTreeEntry):Void
	{
		validateUniqueEntryId(entry.id);
		arrangement++;
		entries.set(entry.id, entry);
		entry.__setIndex(entryIds.length);
		entryIds.push(entry.id);
		var pageId = entry.pageId;
		if (pageId != null)
		{
			var localKey = buildLocalPageEntryKey(pageId, entry.sourceName);
			if (entryIdsByLocalPageKey.exists(localKey))
			{
				throw new ArgumentError("TextureTree already contains a local page entry for `" + pageId + "/" + (entry.sourceName != null ? entry.sourceName : "") + "`.");
			}
			entryIdsByLocalPageKey.set(localKey, entry.id);
			var pageEntryIds = entryIdsByPageId.get(pageId);
			if (pageEntryIds == null)
			{
				pageEntryIds = [];
				entryIdsByPageId.set(pageId, pageEntryIds);
			}
			pageEntryIds.push(entry.id);
			if (entry.page != null)
			{
				entry.page.__setEntryCount(pageEntryIds.length);
			}
		}
	}

	private function registerManagedEntry(id:String, texture:Texture, page:TextureTreePage, pageWasNew:Bool):Void
	{
		var entry = new TextureTreeEntry(this, id, texture, page, id, true);
		// Before anything is cut from it
		if (options.resolveBuildMode(runtime) == CPU) texture.__movable = true;
		registerEntry(entry);
		contentRevision++;
		if (pageWasNew)
		{
			layoutRevision++;
			dispatchChange(TextureResourceChangeType.PAGE_ADDED, page, null);
		}
		else
		{
			dispatchChange(TextureResourceChangeType.PAGE_UPDATED, page, null);
		}
		dispatchChange(TextureResourceChangeType.ENTRY_ADDED, page, entry);
	}

	private function registerManagedOverflowEntry(id:String, texture:Texture, ownsAsset:Bool):Void
	{
		var pageId = "managed/overflow/" + nextManagedOverflowPageId++;
		var bookPage:TextureBookPage = null;
		var layer = -1;
		var bookId:String = null;
		if (texture.nativeWidth == options.pageWidth && texture.nativeHeight == options.pageHeight && isCompatibleScale(texture))
		{
			bookPage = getDefaultBook().addTexturePage(pageId, texture, pageId, false);
			layer = bookPage.layer;
			bookId = DEFAULT_BOOK_ID;
		}
		var page = new TextureTreePage(this, pageId, texture, null, layer, true, ownsAsset);
		registerPage(page, bookPage, bookId);
		var entry = new TextureTreeEntry(this, id, texture, page, null, true);
		registerEntry(entry);
		contentRevision++;
		layoutRevision++;
		dispatchChange(TextureResourceChangeType.PAGE_ADDED, page, null);
		dispatchChange(TextureResourceChangeType.ENTRY_ADDED, page, entry);
	}

	private function registerPage(page:TextureTreePage, ?bookPage:TextureBookPage, ?bookId:String):Void
	{
		pages.set(page.id, page);
		page.__attachBackingPage(bookPage);
		page.__setBookId(bookPage != null ? bookId : null);
		if (bookPage == null)
		{
			localPageIds.push(page.id);
		}
		reindexPages();
	}

	private function removeEntriesForPage(pageId:String, dispatchRemovals:Bool = false):Void
	{
		var ids = entryIdsByPageId.get(pageId);
		if (ids == null) return;
		var copy = ids.copy();
		for (entryId in copy)
		{
			var entry = entries.get(entryId);
			if (entry != null)
			{
				unregisterEntry(entry, dispatchRemovals);
			}
		}
		entryIdsByPageId.remove(pageId);
	}

	/** Closes the gaps that removed entries left. Many may go at once, so it waits until an index matters. */
	@:allow(gx.textures.TextureTreeEntry)
	private function settleIndices():Void
	{
		if (removedIds == 0) return;
		removedIds = 0;
		var count = 0;
		for (id in entryIds) if (id != null)
		{
			var entry = entries.get(id);
			if (entry != null) entry.__setIndex(count);
			entryIds[count++] = id;
		}
		entryIds.resize(count);
	}

	private function reindexPages():Void
	{
		syncBookBackedPageIndices();
		syncLocalPageIndices();
	}

	private function syncBookBackedPageIndices():Void
	{
		var offset = 0;
		for (bookId in bookIds)
		{
			var book = books.get(bookId);
			if (book == null) continue;
			for (pageId in book.getPageIds())
			{
				var page = pages.get(pageId);
				var backingPage = book.getPage(pageId);
				if (page != null && backingPage != null)
				{
					page.__attachBackingPage(backingPage);
					page.__setBookId(bookId);
					page.__setIndex(offset + backingPage.index);
				}
			}
			offset += book.pageCount;
		}
	}

	private function syncLocalPageIndices():Void
	{
		var baseIndex = 0;
		for (bookId in bookIds)
		{
			var book = books.get(bookId);
			if (book != null) baseIndex += book.pageCount;
		}
		for (localIndex in 0...localPageIds.length)
		{
			var id = localPageIds[localIndex];
			var index = baseIndex + localIndex;
			localPageIndexById.set(id, index);
			var page = pages.get(id);
			if (page != null) page.__setIndex(index);
		}
	}

	private function unregisterEntry(entry:TextureTreeEntry, dispatchRemoval:Bool = false):Void
	{
		if (entry == null || !entries.exists(entry.id)) return;
		var page = entry.page;
		arrangement++;
		removeAliasesForEntry(entry.id);
		entries.remove(entry.id);
		entryIds[entry.__index] = null;
		removedIds++;
		// A tree whose indices nobody asks for has to close them too, now and then
		if (removedIds > 64 && removedIds > entryIds.length >> 1) settleIndices();
		var pageId = entry.pageId;
		if (pageId != null)
		{
			var localKey = buildLocalPageEntryKey(pageId, entry.sourceName);
			entryIdsByLocalPageKey.remove(localKey);
			var ids = entryIdsByPageId.get(pageId);
			if (ids != null)
			{
				ids.remove(entry.id);
				if (ids.length == 0) entryIdsByPageId.remove(pageId);
				else entryIdsByPageId.set(pageId, ids);
				var page = pages.get(pageId);
				if (page != null) page.__setEntryCount(ids.length);
			}
		}
		if (dispatchRemoval)
		{
			dispatchChange(TextureResourceChangeType.ENTRY_REMOVED, page, entry);
		}
		entry.__detach();
	}

	private function unregisterPage(page:TextureTreePage):Bool
	{
		if (page == null || !pages.exists(page.id)) return false;
		var wasBackedByBook = page.__hasBackingPage();
		if (wasBackedByBook)
		{
			var book = page.__getBackingBook();
			if (book != null) book.removePage(page.id, false);
		}
		pages.remove(page.id);
		if (!wasBackedByBook)
		{
			localPageIds.remove(page.id);
			localPageIndexById.remove(page.id);
		}
		reindexPages();
		return wasBackedByBook;
	}

	private function getRegisteredPageIds():Array<String>
	{
		var ids:Array<String> = [];
		for (bookId in bookIds)
		{
			var book = books.get(bookId);
			if (book != null)
			{
				ids = ids.concat(book.getPageIds());
			}
		}
		if (localPageIds.length > 0)
		{
			ids = ids.concat(localPageIds.copy());
		}
		return ids;
	}

	private function rebindPageEntries(page:TextureTreePage):Void
	{
		if (page == null || page.atlas == null) return;
		// The atlas has another texture now
		var book = page.__getBackingBook();
		if (book != null)
		{
			book.__replacePageTexture(page.id, page.atlas.texture);
			page.__attachBackingPage(book.getPage(page.id));
		}
		var ids = entryIdsByPageId.get(page.id);
		if (ids == null) return;
		for (entryId in ids.copy())
		{
			var entry = entries.get(entryId);
			if (entry == null || entry.page != page || entry.sourceName == null) continue;
			if (entry.texture.__movable)
			{
				entry.texture.__retarget(page.atlas.texture.data, page.atlas.getRegion(entry.sourceName), page.atlas.getRotation(entry.sourceName));
				entry.__setResolved(entry.texture, page, entry.sourceName);
			}
			else entry.__setResolved(page.atlas.getTexture(entry.sourceName), page, entry.sourceName);
		}
	}

	private function resolvePageArgument(page:Dynamic):TextureTreePage
	{
		if (Std.isOfType(page, TextureTreePage))
		{
			return cast page;
		}
		if (Std.isOfType(page, String))
		{
			return getPage(cast page);
		}
		throw new ArgumentError("TextureTree.compact expects a page id or TextureTreePage.");
	}

	private function validateCompatiblePageTextureForBook(texture:Texture, pageId:String, book:TextureBook):Void
	{
		var bookOptions = book != null ? book.options : null;
		if (texture == null) throw new ArgumentError("TextureTree page `" + pageId + "` requires a root texture.");
		if (bookOptions == null) throw new ArgumentError("TextureTree page `" + pageId + "` requires a target TextureBook.");
		if (texture == null || Math.abs(texture.scale - bookOptions.scale) > 0.00001)
		{
			throw new ArgumentError("TextureTree page `" + pageId + "` has scale " + texture.scale + " but its target book requires " + bookOptions.scale
				+ ".");
		}
		if (texture.nativeWidth != bookOptions.pageWidth || texture.nativeHeight != bookOptions.pageHeight)
		{
			throw new ArgumentError("TextureTree page `" + pageId + "` must be exactly " + bookOptions.pageWidth + "x" + bookOptions.pageHeight
				+ " native pixels for its target book.");
		}
	}

	private function getDefaultBook():TextureBook
	{
		return books != null ? books.get(DEFAULT_BOOK_ID) : null;
	}

	private function requireBook(bookId:String, action:String):TextureBook
	{
		var resolvedBookId = bookId != null && bookId.length > 0 ? bookId : DEFAULT_BOOK_ID;
		var book = books != null ? books.get(resolvedBookId) : null;
		if (book == null)
		{
			throw new ArgumentError("TextureTree." + action + " requires a registered book. Missing book: `" + resolvedBookId + "`.");
		}
		return book;
	}

	private function registerBook(bookId:String, book:TextureBook):Void
	{
		books.set(bookId, book);
		bookIds.push(bookId);
	}

	private function validateUniqueEntryId(id:String):Void
	{
		if (id == null || id.length == 0) throw new ArgumentError("TextureTree entry id must not be empty.");
		if (entries.exists(id)) throw new ArgumentError("TextureTree already contains an entry named `" + id + "`.");
	}

	private function removeAliasesForEntry(entryId:String):Void
	{
		if (entryId == null || aliasIds.length == 0) return;
		var snapshot = aliasIds.copy();
		for (alias in snapshot)
		{
			if (aliasEntryIdsById.get(alias) == entryId)
			{
				aliasEntryIdsById.remove(alias);
				aliasIds.remove(alias);
			}
		}
	}

	private function resolveEntryId(id:String):String
	{
		if (id == null) return null;
		if (entries.exists(id)) return id;
		return aliasEntryIdsById.get(id);
	}

	private function validateAliasId(alias:String):Void
	{
		if (alias == null || alias.length == 0) throw new ArgumentError("TextureTree alias id must not be empty.");
		if (entries.exists(alias)) throw new ArgumentError("TextureTree alias `" + alias + "` collides with an existing entry id.");
	}

	private function validateUniquePageId(id:String):Void
	{
		if (id == null || id.length == 0) throw new ArgumentError("TextureTree page id must not be empty.");
		if (pages.exists(id)) throw new ArgumentError("TextureTree already contains a page named `" + id + "`.");
	}

	private function validateUniqueBookId(id:String):Void
	{
		if (id == null || id.length == 0) throw new ArgumentError("TextureTree book id must not be empty.");
		if (books.exists(id)) throw new ArgumentError("TextureTree already contains a book named `" + id + "`.");
	}
}
