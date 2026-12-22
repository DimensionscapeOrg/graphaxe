package gx.textures;

import gx.errors.ArgumentError;
import gx.errors.StateError;
import gx.math.Rectangle;
import gx.rendering.ITextureRegionWriteContext;
import gx.rendering.ITextureUsageObserver;
import gx.rendering.RenderContext;
import gx.rendering.TextureUploadSpec;
import haxe.ds.ObjectMap;
import haxe.io.Bytes;

/**
 * Virtual texturing by region: many small images (atlas frames, animation parts) kept in one fixed-size GPU texture
 * while they are drawn, each read from its `IRegionSource` on demand and dropped when space is needed for others.
 *
 * Each managed `Texture` keeps its fallback (where it was when added: typically a reduced-size page) and is
 * retargeted (`Texture.placementRevision`) into a cache slot once its region is resident, and back to the fallback
 * when evicted. Drawables keep drawing the same `Texture`; meshes rebuild their UVs when it moves. A region that isn't
 * resident yet draws from its fallback, never blank and never waited on.
 *
 * What is wanted comes from drawing: attached to a `Painter` (`attach`), the cache observes every texture the renderer
 * draws and requests the ones it manages; owners add `touch` for textures drawn some other way (a mesh batch's parts) and
 * `prefetch` for what will draw soon. `update`, once a frame outside rendering, writes requested regions under a byte
 * budget, evicting least recently drawn ones that weren't drawn in the last two frames when the texture is full. Frames
 * are counted by `update` calls.
 *
 * Slots: shelves across the texture, each a height class (regions round up to it); a region takes the first free span
 * of its shelf that fits, or a new shelf from free vertical space. An empty shelf gives its height back.
 *
 * On context loss the texture is allocated again and every region goes back to its fallback until it is drawn again.
 */
class RegionCache implements ITextureUsageObserver
{
	/** Frames a region must go undrawn before it may be evicted (it was drawn in neither the current nor the last). */
	static inline final KEEP_FRAMES = 2;
	/** An eviction of a region drawn within this many frames is thrashing: the cache is smaller than what is drawn. */
	static inline final THRASH_FRAMES = 30;
	/** Thrashing evictions within `THRASH_WINDOW` frames that make a growable cache grow. */
	static inline final THRASH_LIMIT = 16;
	static inline final THRASH_WINDOW = 60;

	/** The texture's size now: it starts at the size `new` was given and may grow up to `maxWidth` x `maxHeight`. */
	public var width(default, null):Int;
	public var height(default, null):Int;
	public final maxWidth:Int;
	public final maxHeight:Int;
	/** Times the cache grew (each time every region went back to its fallback once). */
	public var growths(default, null):Int = 0;
	/** Bytes of region data written per `update` (at least one region is written, however large). */
	public var uploadBudget:Int;
	/** The cache's GPU texture (null until the first `update`). */
	public var texture(default, null):Texture;

	/** Counters for the last `update`, and since creation. */
	public var lastUploads(default, null):Int = 0;
	public var lastUploadBytes(default, null):Int = 0;
	public var lastEvictions(default, null):Int = 0;
	public var totalUploads(default, null):Int = 0;
	public var totalEvictions(default, null):Int = 0;
	/** Regions resident now, and the bytes they take in the texture (slot area, not just their own). */
	public var residentCount(default, null):Int = 0;
	public var residentBytes(default, null):Float = 0;
	/** Requested regions still drawing from their fallback. */
	public var pendingCount(get, never):Int;
	/**
	 * Bumped whenever any managed texture moves (in or out of the cache). Owners that copied UVs from several managed
	 * textures at once (a mesh batch of animation parts) rebuild when it changes.
	 */
	public var revision(default, null):Int = 0;

	final context:ITextureRegionWriteContext;
	var spec:TextureUploadSpec;
	final baseSpec:TextureUploadSpec;
	var thrashEvictions = 0;
	var thrashWindowStart = 0;
	final block:Int;
	final entries = new ObjectMap<Texture, RegionCacheEntry>();
	final queue:Array<RegionCacheEntry> = [];
	var touchedNow:Array<RegionCacheEntry> = [];
	var touchedBefore:Array<RegionCacheEntry> = [];
	final shelves:Array<Shelf> = [];
	/** Free vertical spans `[y, height]`, sorted by y. */
	final freeRows:Array<Int> = [];
	var scratch:Bytes;
	var frame:Int = 1;
	var generation:Int = -1;
	var painter:gx.rendering.Painter;

	/**
	 * A cache of `spec.width` x `spec.height` texels in the storage `spec` describes (the format the sources' bytes are
	 * in) on `context`. `uploadBudget` caps the bytes `update` writes a frame. Given `maxWidth` and `maxHeight` larger, the
	 * cache doubles (width first) whenever it thrashes, evicting regions drawn within the last half second to fit others,
	 * up to that size; `trim` takes it back.
	 */
	public function new(context:ITextureRegionWriteContext, spec:TextureUploadSpec, uploadBudget:Int = 1 << 20, maxWidth:Int = 0, maxHeight:Int = 0)
	{
		if (context == null || spec == null) throw new ArgumentError("A region cache needs a context and a storage description.");
		this.context = context;
		this.spec = baseSpec = spec;
		this.width = spec.width;
		this.height = spec.height;
		this.maxWidth = maxWidth > spec.width ? maxWidth : spec.width;
		this.maxHeight = maxHeight > spec.height ? maxHeight : spec.height;
		this.uploadBudget = uploadBudget;
		block = spec.isCompressed ? spec.blockWidth : 1;
		resetSlots();
	}

	/** Observes `painter`'s draws (one cache per painter). */
	public function attach(painter:gx.rendering.Painter):Void
	{
		if (this.painter != null) detach();
		this.painter = painter;
		painter.textureUsageObserver = this;
	}

	public function detach():Void
	{
		if (painter != null && painter.textureUsageObserver == this) painter.textureUsageObserver = null;
		painter = null;
	}

	/**
	 * Manages `texture`: its texels are region `index` of `source`, `cutWidth` x `cutHeight` texels (block multiples for
	 * compressed storage) with the texture's own region at (`innerX`, `innerY`) inside it. The texture stays where it is
	 * (its fallback) until its region is resident.
	 */
	public function add(texture:Texture, source:IRegionSource, index:Int, cutWidth:Int, cutHeight:Int, innerX:Float, innerY:Float):Void
	{
		if (texture == null || source == null) throw new ArgumentError("A cached region needs a texture and a source.");
		if (entries.exists(texture)) throw new ArgumentError("The texture is already in the cache.");
		if (cutWidth <= 0 || cutHeight <= 0 || cutWidth > maxWidth || cutHeight > maxHeight || cutWidth % block != 0 || cutHeight % block != 0)
			throw new ArgumentError('Region $index (${cutWidth}x$cutHeight) does not fit the cache\'s slots.');
		var entry = new RegionCacheEntry(texture, source, index, cutWidth, cutHeight, innerX, innerY);
		entries.set(texture, entry);
		texture.__movable = true;
	}

	/** Stops managing `texture`, putting it back on its fallback. */
	public function remove(texture:Texture):Void
	{
		var entry = entries.get(texture);
		if (entry == null) return;
		if (entry.state == RESIDENT) evict(entry);
		entry.state = REMOVED;
		entries.remove(texture);
	}

	public inline function manages(texture:Texture):Bool
	{
		return entries.exists(texture);
	}

	public inline function isResident(texture:Texture):Bool
	{
		var entry = entries.get(texture);
		return entry != null && entry.state == RESIDENT;
	}

	/** Marks `texture` drawn this frame (drawables the renderer doesn't report, such as a mesh batch's parts). */
	public function touch(texture:Texture):Void
	{
		var entry = entries.get(texture);
		if (entry != null) mark(entry);
	}

	/** Requests `texture` ahead of its first draw, and keeps it from eviction this frame. */
	public inline function prefetch(texture:Texture):Void
	{
		touch(texture);
	}

	function mark(entry:RegionCacheEntry):Void
	{
		if (entry.lastTouched == frame) return;
		entry.lastTouched = frame;
		touchedNow.push(entry);
		if (entry.state == FALLBACK) {
			entry.state = QUEUED;
			queue.push(entry);
		}
	}

	// ITextureUsageObserver: the renderer reports what it draws

	/** Frames are counted by `update`, not by renders: a game frame may render offscreen several times. */
	public function beforeRender(context:RenderContext):Void {}

	public function observeTexture(texture:Texture):Void
	{
		if (texture == null) return;
		var entry = entries.get(texture);
		if (entry != null) mark(entry);
	}

	/** A replayed frame drew what the last one did. */
	public function replayRetainedFrame():Void
	{
		for (entry in touchedBefore) if (entry.state != REMOVED) mark(entry);
	}

	/**
	 * Once a game frame, outside rendering (it also counts the frames): (re)allocates the texture after context loss,
	 * then writes requested regions into free slots, oldest request first, until `uploadBudget` bytes are written.
	 *
	 * What a source throws is thrown here once the frame is counted. That region is asked for again when it is drawn.
	 */
	public function update():Void
	{
		if (context.isFrameActive()) throw new StateError("Update the region cache outside rendering.");
		lastUploads = lastUploadBytes = lastEvictions = 0;
		if (texture == null || context.getTextureGeneration() != generation || texture.data.disposed) rebuild();
		var written = 0;
		var failed = false;
		var failure:Dynamic = null;
		// A region that can't fit now (everything else drawn lately) goes to the back rather than holding up the rest
		var tries = queue.length;
		while (queue.length > 0 && tries-- > 0 && (written < uploadBudget || lastUploads == 0)) {
			var entry = queue.shift();
			if (entry.state != QUEUED) continue;
			// Asked for long ago and not drawn since: forget it until it is drawn again
			if (frame - entry.lastTouched > KEEP_FRAMES) {
				entry.state = FALLBACK;
				continue;
			}
			if (!allocate(entry) && !(evictFor(entry) && allocate(entry))) {
				// Wanted and no room even after evicting what may go: the same pressure as thrashing
				thrashEvictions++;
				queue.push(entry);
				continue;
			}
			var length = 0;
			try
			{
				length = entry.source.byteLength(entry.index);
				if (scratch == null || scratch.length < length) scratch = Bytes.alloc(Std.int(Math.max(length, scratch != null ? scratch.length * 2 : 65536)));
				entry.source.read(entry.index, scratch);
				context.writeTextureRegion(texture, entry.slotX, entry.shelf.y, entry.cutWidth, entry.cutHeight, scratch, 0, length);
			}
			catch (error:Dynamic)
			{
				release(entry);
				entry.state = FALLBACK;
				failed = true;
				failure = error;
				break;
			}
			entry.state = RESIDENT;
			entry.fallbackData = entry.texture.data;
			entry.fallbackRegion = entry.texture.region;
			var region = entry.texture.region;
			if (entry.cacheRegion == null) entry.cacheRegion = new Rectangle();
			entry.cacheRegion.setTo(entry.slotX + entry.innerX, entry.shelf.y + entry.innerY, region.width, region.height);
			entry.texture.__retarget(texture.data, entry.cacheRegion);
			revision++;
			residentCount++;
			residentBytes += slotBytes(entry);
			written += length;
			lastUploads++;
			totalUploads++;
		}
		lastUploadBytes = written;
		if (frame - thrashWindowStart >= THRASH_WINDOW) {
			if (thrashEvictions >= THRASH_LIMIT) grow();
			thrashEvictions = 0;
			thrashWindowStart = frame;
		}
		// The next frame begins: what this one drew is what a replayed frame draws again
		frame++;
		var swap = touchedBefore;
		touchedBefore = touchedNow;
		touchedNow = swap;
		touchedNow.resize(0);
		if (failed) throw failure;
	}

	inline function get_pendingCount():Int
	{
		var n = 0;
		for (entry in queue) if (entry.state == QUEUED) n++;
		return n;
	}

	/** Doubles the texture (width first, then height) when it can grow; every region comes back as it is drawn again. */
	function grow():Void
	{
		if (width >= maxWidth && height >= maxHeight) return;
		var w = width, h = height;
		if (w < maxWidth && (w <= h || h >= maxHeight)) w = Std.int(Math.min(w * 2, maxWidth)) else h = Std.int(Math.min(h * 2, maxHeight));
		spec = new TextureUploadSpec(w, h, spec.options(), spec.family, spec.internalFormat);
		width = w;
		height = h;
		growths++;
		rebuild();
	}

	/** Back to the size the cache started at (call when what it held is gone, a scene released, say). */
	public function trim():Void
	{
		if (width == baseSpec.width && height == baseSpec.height) return;
		spec = baseSpec;
		width = spec.width;
		height = spec.height;
		if (texture != null) rebuild();
	}

	/** Every region back to its fallback and the slots empty; the texture again from the context. */
	function rebuild():Void
	{
		for (entry in entries) if (entry.state == RESIDENT) {
			restore(entry);
			entry.state = FALLBACK;
		}
		residentCount = 0;
		residentBytes = 0;
		resetSlots();
		if (texture != null && !texture.data.disposed) texture.dispose();
		texture = context.allocateRegionTexture(spec);
		generation = context.getTextureGeneration();
	}

	function evict(entry:RegionCacheEntry, toFit:Bool = false):Void
	{
		if (toFit && frame - entry.lastTouched < THRASH_FRAMES) thrashEvictions++;
		residentBytes -= slotBytes(entry);
		restore(entry);
		release(entry);
		entry.state = FALLBACK;
		residentCount--;
		lastEvictions++;
		totalEvictions++;
	}

	inline function restore(entry:RegionCacheEntry):Void
	{
		entry.texture.__retarget(entry.fallbackData, entry.fallbackRegion);
		revision++;
	}

	/** Evicts regions undrawn for a while, least recently drawn first, until `entry` fits; false when it can't. */
	function evictFor(entry:RegionCacheEntry):Bool
	{
		if (!holds(entry)) return false;
		var candidates:Array<RegionCacheEntry> = [];
		for (other in entries) if (other.state == RESIDENT && frame - other.lastTouched >= KEEP_FRAMES) candidates.push(other);
		if (candidates.length == 0) return false;
		candidates.sort((a, b) -> a.lastTouched - b.lastTouched);
		for (other in candidates) {
			evict(other, true);
			if (fits(entry)) return true;
		}
		return false;
	}

	// Slots

	function resetSlots():Void
	{
		for (shelf in shelves) for (entry in shelf.live) entry.shelf = null;
		shelves.resize(0);
		freeRows.resize(0);
		freeRows.push(0);
		freeRows.push(height);
	}

	/** The shelf height a region of `cutHeight` rounds up to: 16 px steps to 128, 32 to 256, 64 above. */
	inline function heightClass(cutHeight:Int):Int
	{
		var step = cutHeight <= 128 ? 16 : (cutHeight <= 256 ? 32 : 64);
		var h = Math.ceil(cutHeight / step) * step;
		return h > height ? height : h;
	}

	inline function slotBytes(entry:RegionCacheEntry):Float
	{
		return spec.isCompressed
			? (entry.cutWidth / spec.blockWidth) * (entry.shelf != null ? entry.shelf.height : entry.cutHeight) / spec.blockHeight * spec.blockBytes
			: entry.cutWidth * 1.0 * (entry.shelf != null ? entry.shelf.height : entry.cutHeight) * 4;
	}

	/** Whether the texture is large enough for `entry` at all. One that isn't yet waits for it to grow. */
	inline function holds(entry:RegionCacheEntry):Bool
	{
		return entry.cutWidth <= width && entry.cutHeight <= height;
	}

	function fits(entry:RegionCacheEntry):Bool
	{
		var h = heightClass(entry.cutHeight);
		for (shelf in shelves) if (shelf.height == h && shelf.findSpan(entry.cutWidth) >= 0) return true;
		for (i in 0...Std.int(freeRows.length / 2)) if (freeRows[i * 2 + 1] >= h) return true;
		return false;
	}

	function allocate(entry:RegionCacheEntry):Bool
	{
		if (!holds(entry)) return false;
		var h = heightClass(entry.cutHeight);
		for (shelf in shelves) if (shelf.height == h) {
			var x = shelf.findSpan(entry.cutWidth);
			if (x >= 0) {
				shelf.take(x, entry.cutWidth);
				place(entry, shelf, x);
				return true;
			}
		}
		// A new shelf from the first free vertical span tall enough
		for (i in 0...Std.int(freeRows.length / 2)) {
			var y = freeRows[i * 2], span = freeRows[i * 2 + 1];
			if (span < h) continue;
			if (span == h) freeRows.splice(i * 2, 2);
			else {
				freeRows[i * 2] = y + h;
				freeRows[i * 2 + 1] = span - h;
			}
			var shelf = new Shelf(y, h, width);
			shelves.push(shelf);
			shelf.take(0, entry.cutWidth);
			place(entry, shelf, 0);
			return true;
		}
		return false;
	}

	inline function place(entry:RegionCacheEntry, shelf:Shelf, x:Int):Void
	{
		entry.shelf = shelf;
		entry.slotX = x;
		shelf.live.push(entry);
	}

	function release(entry:RegionCacheEntry):Void
	{
		var shelf = entry.shelf;
		if (shelf == null) return;
		entry.shelf = null;
		shelf.live.remove(entry);
		shelf.give(entry.slotX, entry.cutWidth);
		if (shelf.live.length > 0) return;
		// An empty shelf gives its rows back, merged with free neighbours
		shelves.remove(shelf);
		var at = 0;
		while (at < freeRows.length && freeRows[at] < shelf.y) at += 2;
		freeRows.insert(at, shelf.height);
		freeRows.insert(at, shelf.y);
		var i = 0;
		while (i + 2 < freeRows.length) {
			if (freeRows[i] + freeRows[i + 1] == freeRows[i + 2]) {
				freeRows[i + 1] += freeRows[i + 3];
				freeRows.splice(i + 2, 2);
			} else {
				i += 2;
			}
		}
	}
}

private enum abstract RegionState(Int) {
	var FALLBACK = 0;
	var QUEUED = 1;
	var RESIDENT = 2;
	var REMOVED = 3;
}

private class RegionCacheEntry
{
	public final texture:Texture;
	public final source:IRegionSource;
	public final index:Int;
	public final cutWidth:Int;
	public final cutHeight:Int;
	public final innerX:Float;
	public final innerY:Float;
	public var state:RegionState = FALLBACK;
	public var lastTouched:Int = -1000;
	public var shelf:Shelf;
	public var slotX:Int = 0;
	public var fallbackData:TextureData;
	public var fallbackRegion:Rectangle;
	/** Where it sits in the cache texture, reused for each residency. */
	public var cacheRegion:Rectangle;

	public function new(texture:Texture, source:IRegionSource, index:Int, cutWidth:Int, cutHeight:Int, innerX:Float, innerY:Float)
	{
		this.texture = texture;
		this.source = source;
		this.index = index;
		this.cutWidth = cutWidth;
		this.cutHeight = cutHeight;
		this.innerX = innerX;
		this.innerY = innerY;
	}
}

/** A row of slots of one height class: its free spans `[x, width]`, sorted by x. */
private class Shelf
{
	public final y:Int;
	public final height:Int;
	public final live:Array<RegionCacheEntry> = [];
	final free:Array<Int> = [];

	public function new(y:Int, height:Int, width:Int)
	{
		this.y = y;
		this.height = height;
		free.push(0);
		free.push(width);
	}

	/** The x of the first free span at least `w` wide, or -1. */
	public function findSpan(w:Int):Int
	{
		for (i in 0...Std.int(free.length / 2)) if (free[i * 2 + 1] >= w) return free[i * 2];
		return -1;
	}

	public function take(x:Int, w:Int):Void
	{
		for (i in 0...Std.int(free.length / 2)) if (free[i * 2] == x) {
			if (free[i * 2 + 1] == w) free.splice(i * 2, 2);
			else {
				free[i * 2] = x + w;
				free[i * 2 + 1] -= w;
			}
			return;
		}
	}

	public function give(x:Int, w:Int):Void
	{
		var at = 0;
		while (at < free.length && free[at] < x) at += 2;
		free.insert(at, w);
		free.insert(at, x);
		var i = 0;
		while (i + 2 < free.length) {
			if (free[i] + free[i + 1] == free[i + 2]) {
				free[i + 1] += free[i + 3];
				free.splice(i + 2, 2);
			} else {
				i += 2;
			}
		}
	}
}
