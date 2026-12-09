package gx.textures;

import haxe.ds.ObjectMap;
import gx.errors.ArgumentError;
import gx.errors.LookupError;
import gx.errors.StateError;
import gx.events.Event;
import gx.events.EventDispatcher;
import gx.events.TextureBookEvent;
import gx.events.TextureStreamEvent;
import gx.events.TextureTreeEvent;
import gx.math.Rectangle;

/**
 * Lightweight registry that maps tile ids to textures and optional tile animations.
 *
 * A tileset does not own the textures it references. It can also bind tile-id ranges to higher-
 * level sources such as `TextureTree` pages, `TextureTree` entries, or `TextureStream` page grids
 * while still exposing flat `Texture` lookup for `TileMap`.
 */
class Tileset extends EventDispatcher
{
	private var animations:Map<Int, TilesetAnimation> = new Map();
	private var sourceBindings:Array<TilesetSourceBinding> = [];
	private var textures:Array<Texture> = [];
	/** The tiles that changed since `Event.CHANGE` was last sent, all of them from `changedFirst` to before `changedEnd`. */
	private var changedFirst:Int = 0;
	private var changedEnd:Int = 0;
	/**
	 * Per-tile ownership flags parallel to `textures`.
	 *
	 * A slot is `true` only when the tileset itself constructed the `Texture` wrapper occupying it
	 * (the regular grid-slicing paths). Caller-supplied, atlas-shared, and book/stream-sourced
	 * textures are `false` so `dispose()` never frees memory the tileset does not own.
	 */
	private var textureOwnership:Array<Bool> = [];
	private var textureStreamBindingCount:Int = 0;
	private var textureStreamBindingIndices:Array<Int> = [];
	private var textureStreamBindings:Map<Int, TilesetTextureStreamGridBinding> = new Map();
	/** An index is given out once: who still has that of a binding that is gone must not take another for it. */
	private var nextTextureStreamBindingIndex:Int = 0;

	/** Monotonic revision that increments whenever tile content changes. */
	public var contentRevision(default, null):Int = 0;
	/** Grid column count when the tileset was generated from a regular texture grid. */
	public var gridColumns(default, null):Int = 0;
	/** Grid row count when the tileset was generated from a regular texture grid. */
	public var gridRows(default, null):Int = 0;
	/** Native tile height for grid-backed tilesets. */
	public var gridTileHeight(default, null):Int = 0;
	/** Native tile width for grid-backed tilesets. */
	public var gridTileWidth(default, null):Int = 0;
	/** Whether the tileset currently contains any `TextureStream`-backed tile bindings. */
	public var hasStreamingBindings(get, never):Bool;
	/** Whether the tileset has regular grid metadata. */
	public var isGridBacked(get, never):Bool;
	/** Monotonic revision that increments whenever tile-id layout assumptions change. */
	public var layoutRevision(default, null):Int = 0;
	/** Number of tile slots currently stored in the tileset. */
	public var numTiles(get, never):Int;

	/** Creates an empty tileset. */
	public function new()
	{
		super();
	}

	/**
	 * Creates a tileset by slicing a texture into a regular grid.
	 *
	 * @param texture Source texture.
	 * @param tileWidth Tile width in logical pixels.
	 * @param tileHeight Tile height in logical pixels.
	 * @param margin Outer margin around the grid.
	 * @param spacing Spacing between tiles.
	 * @return Generated tileset.
	 * @throws ArgumentError If the texture is null or the tile size is invalid.
	 */
	public static function fromTextureGrid(texture:Texture, tileWidth:Int, tileHeight:Int, margin:Int = 0, spacing:Int = 0):Tileset
	{
		if (texture == null) throw new ArgumentError("Texture must not be null.");
		var metrics = TilesetBindingTools.measureGrid(texture.region.width, texture.region.height, tileWidth, tileHeight, margin, spacing);
		if (metrics.tileCount <= 0) throw new ArgumentError("Texture grid does not contain any tiles.");

		var tileset = new Tileset();
		var generated = TilesetBindingTools.buildGridTextures(texture, metrics.logicalWidth, metrics.logicalHeight, tileWidth, tileHeight, margin, spacing, metrics.tileCount);
		for (tileId in 0...generated.length)
		{
			// Grid slices are SubTexture wrappers the tileset constructs and solely references, so it owns
			// and disposes them. They share (do not own) the caller-supplied page's GPU data, so disposing
			// them never frees the source page texture (e.g. AssetManager's name + "@texture" entry).
			tileset.setTileTextureRaw(tileId, generated[tileId], generated[tileId] != null);
		}

		tileset.gridColumns = metrics.columns;
		tileset.gridRows = metrics.rows;
		tileset.gridTileWidth = tileWidth;
		tileset.gridTileHeight = tileHeight;
		return tileset;
	}

	/**
	 * Creates a tileset from atlas entries.
	 *
	 * @param atlas Source texture atlas.
	 * @param names Optional ordered subset of atlas region names.
	 * @return Generated tileset.
	 * @throws ArgumentError If the atlas is null.
	 */
	public static function fromTextureAtlas(atlas:TextureAtlas, ?names:Array<String>):Tileset
	{
		if (atlas == null) throw new ArgumentError("TextureAtlas must not be null.");

		var tileset = new Tileset();
		var textureNames = names != null ? names.copy() : atlas.getNames();
		var tileId = 0;

		for (name in textureNames)
		{
			var texture = atlas.getTexture(name);
			if (texture != null)
			{
				tileset.setTileTextureRaw(tileId++, texture);
			}
		}

		return tileset;
	}

	/**
	 * Creates a tileset range backed by ordered `TextureTree` entry ids.
	 *
	 * Missing entries currently resolve to `null` and are filled automatically if the book later
	 * publishes them.
	 */
	public static function fromTextureTreeEntries(book:TextureTree, entryIds:Array<String>, firstTileId:Int = 0):Tileset
	{
		return new Tileset().bindTextureTreeEntries(book, entryIds, firstTileId);
	}

	/**
	 * Creates a tileset range backed by ordered `TextureBook` entry ids.
	 */
	public static function fromTextureBookEntries(book:TextureBook, entryIds:Array<String>, firstTileId:Int = 0):Tileset
	{
		return new Tileset().bindTextureBookEntries(book, entryIds, firstTileId);
	}

	/**
	 * Creates a tileset range by slicing a fixed `TextureTree` page into a regular grid.
	 *
	 * The page can be bound before it exists; the book's page-size contract defines the grid shape.
	 */
	public static function fromTextureTreePageGrid(book:TextureTree, pageId:String, tileWidth:Int, tileHeight:Int, margin:Int = 0, spacing:Int = 0, firstTileId:Int = 0):Tileset
	{
		return new Tileset().bindTextureTreePageGrid(book, pageId, tileWidth, tileHeight, margin, spacing, firstTileId);
	}

	/**
	 * Creates a tileset range by slicing a `TextureBook` page into a regular grid.
	 */
	public static function fromTextureBookPageGrid(book:TextureBook, pageId:String, tileWidth:Int, tileHeight:Int, margin:Int = 0, spacing:Int = 0,
			firstTileId:Int = 0):Tileset
	{
		return new Tileset().bindTextureBookPageGrid(book, pageId, tileWidth, tileHeight, margin, spacing, firstTileId);
	}

	/**
	 * Creates a tileset range by slicing one `TextureStream` entry into a regular grid.
	 *
	 * Provide `logicalWidth` and `logicalHeight` when the entry might not yet be registered or when
	 * the stream has not learned the entry's logical size yet.
	 */
	public static function fromTextureStreamPageGrid(stream:TextureStream, entryId:String, tileWidth:Int, tileHeight:Int, margin:Int = 0, spacing:Int = 0,
			firstTileId:Int = 0, logicalWidth:Float = 0.0, logicalHeight:Float = 0.0, requestLevel:Int = -1):Tileset
	{
		return new Tileset().bindTextureStreamPageGrid(stream, entryId, tileWidth, tileHeight, margin, spacing, firstTileId, logicalWidth, logicalHeight, requestLevel);
	}

	/**
	 * Adds or replaces a tile texture by id.
	 *
	 * If the destination tile id belongs to a bound source range, that binding is removed first so
	 * the manual tile assignment stays authoritative.
	 *
	 * @param id Tile id.
	 * @param texture Tile texture.
	 * @throws ArgumentError If `id` is negative or `texture` is null.
	 */
	public function addTile(id:Int, texture:Texture):Void
	{
		if (id < 0) throw new ArgumentError("Tile id must be non-negative.");
		if (texture == null) throw new ArgumentError("Tile texture must not be null.");

		var oldLength = textures.length;
		var bindingChanged = removeBindingsOverlapping(id, 1);
		clearStreamBindingRange(id, 1);
		var changed = setTileTextureRaw(id, texture);
		if (!changed && !bindingChanged) return;

		dispatchTilesetChange(id, 1, textures.length != oldLength || bindingChanged);
	}

	/**
	 * Adds or replaces a tile animation.
	 *
	 * @param id Animation id, typically matching the base tile id.
	 * @param frames Frame tile ids in playback order.
	 * @param fps Playback speed.
	 * @param loop Whether the animation loops.
	 * @throws ArgumentError If the id, frame list, or fps is invalid.
	 */
	public function addAnimation(id:Int, frames:Array<Int>, fps:Float, loop:Bool = true):Void
	{
		if (id < 0) throw new ArgumentError("Animation id must be non-negative.");
		if (frames == null || frames.length == 0) throw new ArgumentError("Animation frames must not be empty.");
		if (fps <= 0.0) throw new ArgumentError("Animation fps must be positive.");

		animations.set(id, new TilesetAnimation(frames.copy(), fps, loop));
		dispatchTilesetChange(id, 1, false);
	}

	/**
	 * Binds an ordered `TextureTree` entry list into this tileset.
	 *
	 * The binding listens to the book and refreshes the affected tile range automatically when the
	 * underlying entries change.
	 */
	public function bindTextureTreeEntries(book:TextureTree, entryIds:Array<String>, firstTileId:Int = 0):Tileset
	{
		if (book == null) throw new ArgumentError("TextureTree must not be null.");
		if (entryIds == null || entryIds.length == 0) throw new ArgumentError("TextureTree entry ids must not be empty.");
		if (firstTileId < 0) throw new ArgumentError("First tile id must be non-negative.");

		var oldLength = textures.length;
		var bindingChanged = removeBindingsOverlapping(firstTileId, entryIds.length);
		clearStreamBindingRange(firstTileId, entryIds.length);

		var binding = new TilesetTextureTreeEntriesBinding(book, entryIds.copy(), firstTileId);
		binding.listener = function(_:TextureTreeEvent):Void
		{
			rebuildTextureTreeEntriesBinding(binding);
		};
		book.addEventListener(TextureTreeEvent.CHANGE, binding.listener);
		sourceBindings.push(binding);

		applyBoundTextures(firstTileId, binding.resolveTextures());
		dispatchTilesetChange(firstTileId, binding.tileCount, textures.length != oldLength || bindingChanged);
		return this;
	}

	/**
	 * Binds an ordered `TextureBook` entry list into this tileset.
	 */
	public function bindTextureBookEntries(book:TextureBook, entryIds:Array<String>, firstTileId:Int = 0):Tileset
	{
		if (book == null) throw new ArgumentError("TextureBook must not be null.");
		if (entryIds == null || entryIds.length == 0) throw new ArgumentError("TextureBook entry ids must not be empty.");
		if (firstTileId < 0) throw new ArgumentError("First tile id must be non-negative.");

		var oldLength = textures.length;
		var bindingChanged = removeBindingsOverlapping(firstTileId, entryIds.length);
		clearStreamBindingRange(firstTileId, entryIds.length);

		var binding = new TilesetTextureBookEntriesBinding(book, entryIds.copy(), firstTileId);
		binding.listener = function(_:TextureBookEvent):Void
		{
			rebuildTextureBookEntriesBinding(binding);
		};
		book.addEventListener(TextureBookEvent.CHANGE, binding.listener);
		sourceBindings.push(binding);

		applyBoundTextures(firstTileId, binding.resolveTextures());
		dispatchTilesetChange(firstTileId, binding.tileCount, textures.length != oldLength || bindingChanged);
		return this;
	}

	/**
	 * Binds a fixed `TextureTree` page as a regular tile grid inside this tileset.
	 *
	 * The page can be absent at bind time. When it later appears, the tileset refreshes the bound
	 * range automatically.
	 */
	public function bindTextureTreePageGrid(book:TextureTree, pageId:String, tileWidth:Int, tileHeight:Int, margin:Int = 0, spacing:Int = 0, firstTileId:Int = 0):Tileset
	{
		if (book == null) throw new ArgumentError("TextureTree must not be null.");
		if (pageId == null || pageId.length == 0) throw new ArgumentError("TextureTree page id must not be empty.");
		if (firstTileId < 0) throw new ArgumentError("First tile id must be non-negative.");

		var logicalWidth = book.options.pageWidth / book.options.scale;
		var logicalHeight = book.options.pageHeight / book.options.scale;
		var metrics = TilesetBindingTools.measureGrid(logicalWidth, logicalHeight, tileWidth, tileHeight, margin, spacing);
		if (metrics.tileCount <= 0) throw new ArgumentError("TextureTree page grid does not contain any tiles.");

		var oldLength = textures.length;
		var bindingChanged = removeBindingsOverlapping(firstTileId, metrics.tileCount);
		clearStreamBindingRange(firstTileId, metrics.tileCount);

		var binding = new TilesetTextureTreePageGridBinding(book, pageId, firstTileId, metrics.tileCount, tileWidth, tileHeight, margin, spacing, logicalWidth, logicalHeight);
		binding.listener = function(_:TextureTreeEvent):Void
		{
			rebuildTextureTreePageGridBinding(binding);
		};
		book.addEventListener(TextureTreeEvent.CHANGE, binding.listener);
		sourceBindings.push(binding);

		applyBoundTextures(firstTileId, binding.resolveTextures());
		if (oldLength == 0 && firstTileId == 0)
		{
			gridColumns = metrics.columns;
			gridRows = metrics.rows;
			gridTileWidth = tileWidth;
			gridTileHeight = tileHeight;
		}
		dispatchTilesetChange(firstTileId, binding.tileCount, textures.length != oldLength || bindingChanged);
		return this;
	}

	/**
	 * Binds a fixed `TextureBook` page as a regular tile grid inside this tileset.
	 */
	public function bindTextureBookPageGrid(book:TextureBook, pageId:String, tileWidth:Int, tileHeight:Int, margin:Int = 0, spacing:Int = 0, firstTileId:Int = 0):Tileset
	{
		if (book == null) throw new ArgumentError("TextureBook must not be null.");
		if (pageId == null || pageId.length == 0) throw new ArgumentError("TextureBook page id must not be empty.");
		if (firstTileId < 0) throw new ArgumentError("First tile id must be non-negative.");

		var logicalWidth = book.options.pageWidth / book.options.scale;
		var logicalHeight = book.options.pageHeight / book.options.scale;
		var metrics = TilesetBindingTools.measureGrid(logicalWidth, logicalHeight, tileWidth, tileHeight, margin, spacing);
		if (metrics.tileCount <= 0) throw new ArgumentError("TextureBook page grid does not contain any tiles.");

		var oldLength = textures.length;
		var bindingChanged = removeBindingsOverlapping(firstTileId, metrics.tileCount);
		clearStreamBindingRange(firstTileId, metrics.tileCount);

		var binding = new TilesetTextureBookPageGridBinding(book, pageId, firstTileId, metrics.tileCount, tileWidth, tileHeight, margin, spacing, logicalWidth,
			logicalHeight);
		binding.listener = function(_:TextureBookEvent):Void
		{
			rebuildTextureBookPageGridBinding(binding);
		};
		book.addEventListener(TextureBookEvent.CHANGE, binding.listener);
		sourceBindings.push(binding);

		applyBoundTextures(firstTileId, binding.resolveTextures());
		if (oldLength == 0 && firstTileId == 0)
		{
			gridColumns = metrics.columns;
			gridRows = metrics.rows;
			gridTileWidth = tileWidth;
			gridTileHeight = tileHeight;
		}
		dispatchTilesetChange(firstTileId, binding.tileCount, textures.length != oldLength || bindingChanged);
		return this;
	}

	/**
	 * Binds one `TextureStream` entry as a regular tile grid inside this tileset.
	 *
	 * The stream entry can be absent at bind time when explicit logical dimensions are supplied. The
	 * tileset refreshes the affected tile range automatically as the stream changes residency.
	 */
	public function bindTextureStreamPageGrid(stream:TextureStream, entryId:String, tileWidth:Int, tileHeight:Int, margin:Int = 0, spacing:Int = 0, firstTileId:Int = 0,
			logicalWidth:Float = 0.0, logicalHeight:Float = 0.0, requestLevel:Int = -1):Tileset
	{
		if (stream == null) throw new ArgumentError("TextureStream must not be null.");
		if (entryId == null || entryId.length == 0) throw new ArgumentError("TextureStream entry id must not be empty.");
		if (firstTileId < 0) throw new ArgumentError("First tile id must be non-negative.");

		var entry = stream.getEntry(entryId);
		var resolvedLogicalWidth = logicalWidth > 0.0 ? logicalWidth : (entry != null && entry.logicalWidth > 0.0 ? entry.logicalWidth : (entry != null && entry.texture != null ? entry.texture.frameWidth : 0.0));
		var resolvedLogicalHeight = logicalHeight > 0.0 ? logicalHeight : (entry != null && entry.logicalHeight > 0.0 ? entry.logicalHeight : (entry != null && entry.texture != null ? entry.texture.frameHeight : 0.0));
		var metrics = TilesetBindingTools.measureGrid(resolvedLogicalWidth, resolvedLogicalHeight, tileWidth, tileHeight, margin, spacing);
		if (metrics.tileCount <= 0) throw new ArgumentError("TextureStream page grid does not contain any tiles. Provide logical dimensions when the stream entry is not yet resident.");

		var oldLength = textures.length;
		var bindingChanged = removeBindingsOverlapping(firstTileId, metrics.tileCount);
		var bindingIndex = nextTextureStreamBindingIndex++;
		var binding = new TilesetTextureStreamGridBinding(stream, entryId, firstTileId, metrics.tileCount, tileWidth, tileHeight, margin, spacing, resolvedLogicalWidth,
			resolvedLogicalHeight, requestLevel, bindingIndex);
		binding.listener = function(event:TextureStreamEvent):Void
		{
			if (event == null) return;
			if (event.changeType == TextureResourceChangeType.CLEARED || event.entryId == binding.entryId)
			{
				switch (event.changeType)
				{
					case TextureResourceChangeType.ENTRY_ADDED, TextureResourceChangeType.ENTRY_REMOVED, TextureResourceChangeType.RESIDENT_CHANGED,
						TextureResourceChangeType.EVICTED, TextureResourceChangeType.CLEARED:
						rebuildTextureStreamGridBinding(binding);
					default:
				}
			}
		};
		stream.addEventListener(TextureStreamEvent.CHANGE, binding.listener);
		sourceBindings.push(binding);
		textureStreamBindings.set(bindingIndex, binding);
		textureStreamBindingCount++;
		assignStreamBindingRange(firstTileId, metrics.tileCount, bindingIndex);

		applyBoundTextures(firstTileId, binding.resolveTextures());
		if (oldLength == 0 && firstTileId == 0)
		{
			gridColumns = metrics.columns;
			gridRows = metrics.rows;
			gridTileWidth = tileWidth;
			gridTileHeight = tileHeight;
		}
		dispatchTilesetChange(firstTileId, binding.tileCount, textures.length != oldLength || bindingChanged);
		return this;
	}

	/**
	 * Releases tileset state and disposes the tile textures it owns.
	 *
	 * Only textures the tileset constructed itself (regular grid slices produced by `fromTextureGrid`)
	 * are disposed, and each unique `Texture` is disposed at most once even when shared across many tile
	 * slots. Caller-supplied, atlas-shared, and book/stream-sourced textures are left untouched because
	 * the tileset does not own them. Owned grid slices are `SubTexture` views, so disposing them releases
	 * the wrapper without freeing the source page's GPU data (e.g. a page cached by `AssetManager` under
	 * `name + "@texture"`), avoiding a double free.
	 */
	public function dispose():Void
	{
		detachAllBindings();
		removeEventListeners();
		disposeOwnedTextures();
		animations = new Map();
		textures = [];
		textureOwnership = [];
		textureStreamBindingIndices = [];
		textureStreamBindings = new Map();
		textureStreamBindingCount = 0;
		gridColumns = 0;
		gridRows = 0;
		gridTileWidth = 0;
		gridTileHeight = 0;
	}

	private function disposeOwnedTextures():Void
	{
		var disposed:ObjectMap<Texture, Bool> = new ObjectMap();
		for (id in 0...textures.length)
		{
			if (id >= textureOwnership.length || !textureOwnership[id]) continue;
			var texture = textures[id];
			if (texture == null || disposed.exists(texture)) continue;
			disposed.set(texture, true);
			texture.dispose();
		}
	}

	/**
	 * Assigns all unique tile textures to a texture-array family.
	 *
	 * This can be used to combine tilesets with atlas-page or same-sized page batching. The method
	 * deduplicates shared texture payloads automatically, so atlas-backed tilesets only assign each
	 * root texture once.
	 *
	 * @param family Target texture-array family.
	 * @param layer Optional explicit starting layer, or `-1` to append.
	 * @return This tileset.
	 * @throws ArgumentError If `family` is null.
	 * @throws StateError If the tileset contains no textures.
	 */
	public function assignArrayFamily(family:TextureArrayFamily, layer:Int = -1):Tileset
	{
		if (family == null) throw new ArgumentError("TextureArrayFamily must not be null.");

		var visited:ObjectMap<TextureData, Bool> = new ObjectMap();
		var assigned:Bool = false;
		var nextLayer = layer;
		for (texture in textures)
		{
			if (texture == null || texture.data == null) continue;
			if (visited.exists(texture.data)) continue;
			visited.set(texture.data, true);
			if (texture.data.arrayFamily == family)
			{
				assigned = true;
				if (nextLayer >= 0) nextLayer++;
				continue;
			}

			family.addTextureData(texture.data, nextLayer);
			assigned = true;
			if (nextLayer >= 0) nextLayer++;
		}

		if (!assigned) throw new StateError("Tileset does not contain any textures to assign.");
		return this;
	}

	/**
	 * Marks the tileset as grid-backed using explicit layout metadata.
	 *
	 * @param columns Grid column count.
	 * @param rows Grid row count.
	 * @param tileWidth Tile width in logical pixels.
	 * @param tileHeight Tile height in logical pixels.
	 * @return This tileset.
	 * @throws ArgumentError If any dimension is non-positive.
	 */
	public function setGridLayout(columns:Int, rows:Int, tileWidth:Int, tileHeight:Int):Tileset
	{
		if (columns <= 0 || rows <= 0) throw new ArgumentError("Grid layout dimensions must be positive.");
		if (tileWidth <= 0 || tileHeight <= 0) throw new ArgumentError("Grid tile dimensions must be positive.");
		gridColumns = columns;
		gridRows = rows;
		gridTileWidth = tileWidth;
		gridTileHeight = tileHeight;
		layoutRevision++;
		dispatchEventWith(Event.CHANGE, false, new TilesetChange(this, 0, 0, true));
		return this;
	}

	/**
	 * Returns a tile texture by id.
	 *
	 * @param id Tile id.
	 * @return Tile texture, or `null` when no texture is registered for the id.
	 */
	public function getTexture(id:Int):Texture
	{
		return id >= 0 && id < textures.length ? textures[id] : null;
	}

	/**
	 * Returns tile animation metadata by id.
	 *
	 * @param id Animation id.
	 * @return Animation metadata, or `null` when the id is not animated.
	 */
	public function getAnimation(id:Int):TilesetAnimation
	{
		return animations.get(id);
	}

	/**
	 * Returns whether a tile or explicit animation id is animated.
	 *
	 * @param id Animation id.
	 * @return `true` when animation metadata exists for the id.
	 */
	public function hasAnimation(id:Int):Bool
	{
		return animations.exists(id);
	}

	/**
	 * Converts grid coordinates to a tile id.
	 *
	 * @param column Grid column.
	 * @param row Grid row.
	 * @return Tile id inside the grid-backed layout.
	 * @throws StateError If the tileset is not grid-backed.
	 * @throws LookupError If the coordinates are out of range.
	 */
	public function getGridId(column:Int, row:Int):Int
	{
		if (!isGridBacked) throw new StateError("Tileset is not grid-backed.");
		if (column < 0 || column >= gridColumns) throw new LookupError("Grid column out of range.");
		if (row < 0 || row >= gridRows) throw new LookupError("Grid row out of range.");
		return row * gridColumns + column;
	}

	/**
	 * Resolves the active animation frame index for a tile at a given time.
	 *
	 * @param tileId Base tile id.
	 * @param overrideAnimationId Optional explicit animation id, or `-1` to use the tile id.
	 * @param timeSeconds Global animation time in seconds.
	 * @param phaseOffset Additional time offset applied before frame resolution.
	 * @param speedScale Playback speed multiplier.
	 * @return Frame index inside the animation, or `-1` when no animation applies.
	 */
	public function resolveFrameIndex(tileId:Int, overrideAnimationId:Int, timeSeconds:Float, phaseOffset:Float, speedScale:Float):Int
	{
		var animation = resolveAnimation(tileId, overrideAnimationId);
		if (animation == null) return -1;

		var effectiveTime = (timeSeconds + phaseOffset) * (speedScale > 0.0 ? speedScale : 1.0);
		// So many frames since 1970, which is when a browser's clock began, are more than an Int holds
		var frameProgress = Math.ffloor(effectiveTime * animation.fps);
		var length = animation.frames.length;
		if (animation.loop)
		{
			if (length == 0) return -1;
			return Std.int(frameProgress - Math.ffloor(frameProgress / length) * length);
		}

		if (frameProgress < 0) return 0;
		if (frameProgress >= length) return length - 1;
		return Std.int(frameProgress);
	}

	/**
	 * Resolves the tile id that should be displayed for a cell at a given time.
	 *
	 * @param tileId Base tile id.
	 * @param overrideAnimationId Optional explicit animation id, or `-1` to use the tile id.
	 * @param timeSeconds Global animation time in seconds.
	 * @param phaseOffset Additional time offset applied before frame resolution.
	 * @param speedScale Playback speed multiplier.
	 * @return Active tile id after animation resolution.
	 */
	public function resolveTileId(tileId:Int, overrideAnimationId:Int, timeSeconds:Float, phaseOffset:Float, speedScale:Float):Int
	{
		var animation = resolveAnimation(tileId, overrideAnimationId);
		if (animation == null)
		{
			return tileId;
		}

		var frameIndex = resolveFrameIndex(tileId, overrideAnimationId, timeSeconds, phaseOffset, speedScale);
		if (frameIndex < 0 || frameIndex >= animation.frames.length) return tileId;
		return animation.frames[frameIndex];
	}

	/**
	 * Resolves the texture that should be displayed for a tile at a given time.
	 *
	 * @param tileId Base tile id.
	 * @param overrideAnimationId Optional explicit animation id, or `-1` to use the tile id.
	 * @param timeSeconds Global animation time in seconds.
	 * @param phaseOffset Additional time offset applied before frame resolution.
	 * @param speedScale Playback speed multiplier.
	 * @return Current tile texture, falling back to the base tile when no animation applies.
	 */
	public function resolveTexture(tileId:Int, overrideAnimationId:Int, timeSeconds:Float, phaseOffset:Float, speedScale:Float):Texture
	{
		return getTexture(resolveTileId(tileId, overrideAnimationId, timeSeconds, phaseOffset, speedScale));
	}

	private function get_hasStreamingBindings():Bool
	{
		return textureStreamBindingCount > 0;
	}

	private function get_numTiles():Int
	{
		return textures.length;
	}

	private function get_isGridBacked():Bool
	{
		return gridColumns > 0 && gridRows > 0;
	}

	@:allow(gx.display.TileMap)
	private inline function __getTextureStreamBindingIndex(tileId:Int):Int
	{
		return tileId >= 0 && tileId < textureStreamBindingIndices.length ? textureStreamBindingIndices[tileId] : -1;
	}

	@:allow(gx.display.TileMapLayer)
	private function __releaseTextureStreamBinding(bindingIndex:Int):Void
	{
		var binding = textureStreamBindings.get(bindingIndex);
		if (binding != null) binding.release();
	}

	@:allow(gx.display.TileMapLayer)
	private function __requestTextureStreamBinding(bindingIndex:Int):Void
	{
		var binding = textureStreamBindings.get(bindingIndex);
		if (binding != null) binding.request();
	}

	private function applyBoundTextures(firstTileId:Int, boundTextures:Array<Texture>):Bool
	{
		if (boundTextures == null || boundTextures.length == 0) return false;
		ensureTileCapacity(firstTileId + boundTextures.length);

		var changed = false;
		for (offset in 0...boundTextures.length)
		{
			var tileId = firstTileId + offset;
			var texture = boundTextures[offset];
			// Source-bound textures (book/stream page grids and entry lists) are rebuilt dynamically by
			// the binding system and view memory owned by the source, so the tileset never owns them.
			textureOwnership[tileId] = false;
			if (textures[tileId] != texture)
			{
				textures[tileId] = texture;
				noteChanged(tileId, 1);
				changed = true;
			}
		}

		return changed;
	}

	private function assignStreamBindingRange(firstTileId:Int, tileCount:Int, bindingIndex:Int):Void
	{
		ensureTileCapacity(firstTileId + tileCount);
		for (offset in 0...tileCount)
		{
			textureStreamBindingIndices[firstTileId + offset] = bindingIndex;
		}
	}

	private function clearStreamBindingRange(firstTileId:Int, tileCount:Int):Void
	{
		ensureTileCapacity(firstTileId + tileCount);
		for (offset in 0...tileCount)
		{
			textureStreamBindingIndices[firstTileId + offset] = -1;
		}
	}

	private function detachAllBindings():Void
	{
		for (binding in sourceBindings.copy())
		{
			detachBinding(binding);
		}
		sourceBindings = [];
	}

	private function detachBinding(binding:TilesetSourceBinding):Void
	{
		if (binding == null) return;
		binding.detach();
		sourceBindings.remove(binding);

		if (Std.isOfType(binding, TilesetTextureStreamGridBinding))
		{
			var streamBinding:TilesetTextureStreamGridBinding = cast binding;
			if (textureStreamBindings.remove(streamBinding.bindingIndex)) textureStreamBindingCount--;
			clearStreamBindingRange(streamBinding.firstTileId, streamBinding.tileCount);
		}
		else
		{
			clearStreamBindingRange(binding.firstTileId, binding.tileCount);
		}
	}

	private function dispatchTilesetChange(firstTileId:Int, tileCount:Int, layoutChanged:Bool):Void
	{
		noteChanged(firstTileId, tileCount);
		dispatchChangedTiles(layoutChanged);
	}

	/** Tells of every tile that was noted since the last time. */
	private function dispatchChangedTiles(layoutChanged:Bool):Void
	{
		contentRevision++;
		if (layoutChanged) layoutRevision++;
		var change = new TilesetChange(this, changedFirst, changedEnd - changedFirst, layoutChanged);
		changedFirst = changedEnd = 0;
		dispatchEventWith(Event.CHANGE, false, change);
	}

	private function noteChanged(firstTileId:Int, tileCount:Int):Void
	{
		if (changedEnd == changedFirst)
		{
			changedFirst = firstTileId;
			changedEnd = firstTileId + tileCount;
			return;
		}
		if (firstTileId < changedFirst) changedFirst = firstTileId;
		if (firstTileId + tileCount > changedEnd) changedEnd = firstTileId + tileCount;
	}

	/** The tiles that the animation with this id shows, or null. */
	@:allow(gx.display.TileMap)
	private inline function __getAnimationFrames(animationId:Int):Array<Int>
	{
		var animation = animations.get(animationId);
		return animation != null ? animation.frames : null;
	}

	private function ensureTileCapacity(required:Int):Void
	{
		while (textures.length < required)
		{
			textures.push(null);
		}
		while (textureOwnership.length < required)
		{
			textureOwnership.push(false);
		}
		while (textureStreamBindingIndices.length < required)
		{
			textureStreamBindingIndices.push(-1);
		}
	}

	private function rebuildTextureTreeEntriesBinding(binding:TilesetTextureTreeEntriesBinding):Void
	{
		if (binding == null || sourceBindings.indexOf(binding) == -1) return;
		if (applyBoundTextures(binding.firstTileId, binding.resolveTextures())) dispatchChangedTiles(false);
	}

	private function rebuildTextureBookEntriesBinding(binding:TilesetTextureBookEntriesBinding):Void
	{
		if (binding == null || sourceBindings.indexOf(binding) == -1) return;
		if (applyBoundTextures(binding.firstTileId, binding.resolveTextures())) dispatchChangedTiles(false);
	}

	private function rebuildTextureTreePageGridBinding(binding:TilesetTextureTreePageGridBinding):Void
	{
		if (binding == null || sourceBindings.indexOf(binding) == -1) return;
		if (applyBoundTextures(binding.firstTileId, binding.resolveTextures())) dispatchChangedTiles(false);
	}

	private function rebuildTextureBookPageGridBinding(binding:TilesetTextureBookPageGridBinding):Void
	{
		if (binding == null || sourceBindings.indexOf(binding) == -1) return;
		if (applyBoundTextures(binding.firstTileId, binding.resolveTextures())) dispatchChangedTiles(false);
	}

	private function rebuildTextureStreamGridBinding(binding:TilesetTextureStreamGridBinding):Void
	{
		if (binding == null || sourceBindings.indexOf(binding) == -1) return;
		if (binding.isAskedInVain())
		{
			// With another index, whoever shows it asks for what comes in its place
			textureStreamBindings.remove(binding.bindingIndex);
			binding.renew(nextTextureStreamBindingIndex++);
			textureStreamBindings.set(binding.bindingIndex, binding);
			assignStreamBindingRange(binding.firstTileId, binding.tileCount, binding.bindingIndex);
		}
		if (applyBoundTextures(binding.firstTileId, binding.resolveTextures())) dispatchChangedTiles(false);
	}

	private function removeBindingsOverlapping(firstTileId:Int, tileCount:Int):Bool
	{
		if (tileCount <= 0) return false;
		var changed = false;
		for (binding in sourceBindings.copy())
		{
			if (binding != null && binding.overlaps(firstTileId, tileCount))
			{
				detachBinding(binding);
				// Those of its tiles that keep their picture don't ask its source for it any more
				noteChanged(binding.firstTileId, binding.tileCount);
				changed = true;
			}
		}
		return changed;
	}

	private inline function resolveAnimation(tileId:Int, overrideAnimationId:Int):TilesetAnimation
	{
		if (overrideAnimationId >= 0 && animations.exists(overrideAnimationId))
		{
			return animations.get(overrideAnimationId);
		}

		return animations.get(tileId);
	}

	private function setTileTextureRaw(id:Int, texture:Texture, owned:Bool = false):Bool
	{
		ensureTileCapacity(id + 1);
		textureOwnership[id] = owned;
		if (textures[id] == texture) return false;
		textures[id] = texture;
		return true;
	}
}

/**
 * Animation metadata stored inside a tileset.
 */
class TilesetAnimation
{
	/** Playback speed in frames per second. */
	public var fps(default, null):Float;
	/** Frame tile ids in playback order. */
	public var frames(default, null):Array<Int>;
	/** Whether the animation loops. */
	public var loop(default, null):Bool;

	/**
	 * Creates tile animation metadata.
	 *
	 * @param frames Frame tile ids in playback order.
	 * @param fps Playback speed in frames per second.
	 * @param loop Whether the animation loops.
	 */
	public function new(frames:Array<Int>, fps:Float, loop:Bool)
	{
		this.frames = frames;
		this.fps = fps;
		this.loop = loop;
	}
}

private class TilesetSourceBinding
{
	public var firstTileId(default, null):Int;
	public var tileCount(default, null):Int;

	public function new(firstTileId:Int, tileCount:Int)
	{
		this.firstTileId = firstTileId;
		this.tileCount = tileCount;
	}

	public function detach():Void {}

	public inline function overlaps(firstTileId:Int, tileCount:Int):Bool
	{
		var bindingEnd = this.firstTileId + this.tileCount;
		var rangeEnd = firstTileId + tileCount;
		return rangeEnd > this.firstTileId && firstTileId < bindingEnd;
	}
}

private final class TilesetTextureTreeEntriesBinding extends TilesetSourceBinding
{
	public var book:TextureTree;
	public var entryIds:Array<String>;
	public var listener:TextureTreeEvent->Void;

	public function new(book:TextureTree, entryIds:Array<String>, firstTileId:Int)
	{
		super(firstTileId, entryIds != null ? entryIds.length : 0);
		this.book = book;
		this.entryIds = entryIds != null ? entryIds : [];
	}

	public override function detach():Void
	{
		if (book != null && listener != null)
		{
			book.removeEventListener(TextureTreeEvent.CHANGE, listener);
		}
		book = null;
		entryIds = [];
		listener = null;
	}

	public function resolveTextures():Array<Texture>
	{
		var resolved:Array<Texture> = [];
		for (entryId in entryIds)
		{
			resolved.push(book != null ? book.getTexture(entryId) : null);
		}
		return resolved;
	}
}

private final class TilesetTextureBookEntriesBinding extends TilesetSourceBinding
{
	public var book:TextureBook;
	public var entryIds:Array<String>;
	public var listener:TextureBookEvent->Void;

	public function new(book:TextureBook, entryIds:Array<String>, firstTileId:Int)
	{
		super(firstTileId, entryIds != null ? entryIds.length : 0);
		this.book = book;
		this.entryIds = entryIds != null ? entryIds : [];
	}

	public override function detach():Void
	{
		if (book != null && listener != null)
		{
			book.removeEventListener(TextureBookEvent.CHANGE, listener);
		}
		book = null;
		entryIds = [];
		listener = null;
	}

	public function resolveTextures():Array<Texture>
	{
		var resolved:Array<Texture> = [];
		for (entryId in entryIds)
		{
			resolved.push(book != null ? book.getTexture(entryId) : null);
		}
		return resolved;
	}
}

private final class TilesetTextureTreePageGridBinding extends TilesetSourceBinding
{
	public var book:TextureTree;
	public var listener:TextureTreeEvent->Void;
	public var logicalHeight:Float;
	public var logicalWidth:Float;
	public var margin:Int;
	public var pageId:String;
	public var spacing:Int;
	public var tileHeight:Int;
	public var tileWidth:Int;

	public function new(book:TextureTree, pageId:String, firstTileId:Int, tileCount:Int, tileWidth:Int, tileHeight:Int, margin:Int, spacing:Int, logicalWidth:Float,
			logicalHeight:Float)
	{
		super(firstTileId, tileCount);
		this.book = book;
		this.pageId = pageId;
		this.tileWidth = tileWidth;
		this.tileHeight = tileHeight;
		this.margin = margin;
		this.spacing = spacing;
		this.logicalWidth = logicalWidth;
		this.logicalHeight = logicalHeight;
	}

	public override function detach():Void
	{
		if (book != null && listener != null)
		{
			book.removeEventListener(TextureTreeEvent.CHANGE, listener);
		}
		book = null;
		listener = null;
	}

	public function resolveTextures():Array<Texture>
	{
		var page = book != null ? book.getPage(pageId) : null;
		var root = page != null ? page.texture : null;
		return TilesetBindingTools.buildGridTextures(root, logicalWidth, logicalHeight, tileWidth, tileHeight, margin, spacing, tileCount);
	}
}

private final class TilesetTextureBookPageGridBinding extends TilesetSourceBinding
{
	public var book:TextureBook;
	public var listener:TextureBookEvent->Void;
	public var logicalHeight:Float;
	public var logicalWidth:Float;
	public var margin:Int;
	public var pageId:String;
	public var spacing:Int;
	public var tileHeight:Int;
	public var tileWidth:Int;

	public function new(book:TextureBook, pageId:String, firstTileId:Int, tileCount:Int, tileWidth:Int, tileHeight:Int, margin:Int, spacing:Int, logicalWidth:Float,
			logicalHeight:Float)
	{
		super(firstTileId, tileCount);
		this.book = book;
		this.pageId = pageId;
		this.tileWidth = tileWidth;
		this.tileHeight = tileHeight;
		this.margin = margin;
		this.spacing = spacing;
		this.logicalWidth = logicalWidth;
		this.logicalHeight = logicalHeight;
	}

	public override function detach():Void
	{
		if (book != null && listener != null)
		{
			book.removeEventListener(TextureBookEvent.CHANGE, listener);
		}
		book = null;
		listener = null;
	}

	public function resolveTextures():Array<Texture>
	{
		var page = book != null ? book.getPage(pageId) : null;
		var root = page != null ? page.texture : null;
		return TilesetBindingTools.buildGridTextures(root, logicalWidth, logicalHeight, tileWidth, tileHeight, margin, spacing, tileCount);
	}
}

private final class TilesetTextureStreamGridBinding extends TilesetSourceBinding
{
	public var bindingIndex(default, null):Int;
	public var entryId:String;
	public var listener:TextureStreamEvent->Void;
	public var logicalHeight:Float;
	public var logicalWidth:Float;
	public var margin:Int;
	public var requestLevel:Int;
	public var spacing:Int;
	public var stream:TextureStream;
	public var tileHeight:Int;
	public var tileWidth:Int;
	/** How many layers show it, and what was asked for them. */
	private var users:Int = 0;
	private var asked:TextureStreamEntry;

	public function new(stream:TextureStream, entryId:String, firstTileId:Int, tileCount:Int, tileWidth:Int, tileHeight:Int, margin:Int, spacing:Int, logicalWidth:Float,
			logicalHeight:Float, requestLevel:Int, bindingIndex:Int)
	{
		super(firstTileId, tileCount);
		this.stream = stream;
		this.entryId = entryId;
		this.tileWidth = tileWidth;
		this.tileHeight = tileHeight;
		this.margin = margin;
		this.spacing = spacing;
		this.logicalWidth = logicalWidth;
		this.logicalHeight = logicalHeight;
		this.requestLevel = requestLevel;
		this.bindingIndex = bindingIndex;
	}

	public override function detach():Void
	{
		if (stream != null && listener != null)
		{
			stream.removeEventListener(TextureStreamEvent.CHANGE, listener);
		}
		while (users > 0) release();
		stream = null;
		listener = null;
	}

	public function release():Void
	{
		if (users == 0) return;
		users--;
		// One that has left its stream has nothing left to let go of
		if (asked != null) asked.release();
		if (users == 0) asked = null;
	}

	public function request():Void
	{
		users++;
		if (asked == null) asked = stream != null ? stream.getEntry(entryId) : null;
		if (asked != null) asked.request(requestLevel);
	}

	/** Whether what was asked for has left the stream, or has been replaced there. */
	public function isAskedInVain():Bool
	{
		return asked != null && stream.getEntry(entryId) != asked;
	}

	/** Begins anew, with nobody who shows it, for those that show it from now on. */
	public function renew(bindingIndex:Int):Void
	{
		this.bindingIndex = bindingIndex;
		users = 0;
		asked = null;
	}

	public function resolveTextures():Array<Texture>
	{
		var entry = stream != null ? stream.getEntry(entryId) : null;
		var root = entry != null ? entry.texture : null;
		return TilesetBindingTools.buildGridTextures(root, logicalWidth, logicalHeight, tileWidth, tileHeight, margin, spacing, tileCount);
	}
}

private final class TilesetBindingTools
{
	public static function buildGridTextures(root:Texture, logicalWidth:Float, logicalHeight:Float, tileWidth:Int, tileHeight:Int, margin:Int, spacing:Int,
			tileCount:Int):Array<Texture>
	{
		var textures:Array<Texture> = [];
		if (tileCount <= 0) return textures;

		for (_ in 0...tileCount)
		{
			textures.push(null);
		}

		if (root == null) return textures;

		var metrics = measureGrid(logicalWidth, logicalHeight, tileWidth, tileHeight, margin, spacing);
		if (metrics.tileCount <= 0) return textures;

		var tileIndex = 0;
		for (row in 0...metrics.rows)
		{
			for (column in 0...metrics.columns)
			{
				if (tileIndex >= tileCount) return textures;
				var regionX = margin + column * (tileWidth + spacing);
				var regionY = margin + row * (tileHeight + spacing);
				textures[tileIndex++] = root.subTexture(new Rectangle(regionX, regionY, tileWidth, tileHeight));
			}
		}

		return textures;
	}

	public static function measureGrid(logicalWidth:Float, logicalHeight:Float, tileWidth:Int, tileHeight:Int, margin:Int, spacing:Int):TilesetGridMetrics
	{
		if (tileWidth <= 0 || tileHeight <= 0) throw new ArgumentError("Tile dimensions must be positive.");
		if (margin < 0 || spacing < 0) throw new ArgumentError("Grid margin and spacing must be zero or greater.");

		var usableWidth = logicalWidth - margin * 2;
		var usableHeight = logicalHeight - margin * 2;
		var columns = usableWidth > 0.0 ? Std.int(Math.floor((usableWidth + spacing) / (tileWidth + spacing))) : 0;
		var rows = usableHeight > 0.0 ? Std.int(Math.floor((usableHeight + spacing) / (tileHeight + spacing))) : 0;
		return new TilesetGridMetrics(logicalWidth, logicalHeight, columns > 0 ? columns : 0, rows > 0 ? rows : 0);
	}
}

private final class TilesetGridMetrics
{
	public var columns(default, null):Int;
	public var logicalHeight(default, null):Float;
	public var logicalWidth(default, null):Float;
	public var rows(default, null):Int;
	public var tileCount(get, never):Int;

	public function new(logicalWidth:Float, logicalHeight:Float, columns:Int, rows:Int)
	{
		this.logicalWidth = logicalWidth;
		this.logicalHeight = logicalHeight;
		this.columns = columns;
		this.rows = rows;
	}

	private function get_tileCount():Int
	{
		return columns * rows;
	}
}
