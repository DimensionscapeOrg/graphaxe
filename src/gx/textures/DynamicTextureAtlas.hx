package gx.textures;

import gx.display.BitmapData;
import gx.errors.ArgumentError;
import gx.errors.StateError;
import gx.math.Rectangle;
import gx.runtime.GraphaxeRuntime;
import gx.rendering.SamplerState;
import gx.textures._internal.AtlasBitmapTools;
import gx.textures._internal.DynamicTextureAtlasPlace;
import gx.textures._internal.ShelfAtlasPacker;
import gx.textures.TextureSmoothing;
import haxe.ds.IntMap;

/**
 * Writable single-page dynamic texture atlas.
 *
 * `DynamicTextureAtlas` extends `TextureAtlas` with packing and upload behavior while keeping the
 * public surface focused on one atlas page.
 */
class DynamicTextureAtlas extends TextureAtlas
{
	private static final ATLAS_NEAREST_SAMPLER:SamplerState = new SamplerState(TextureSmoothing.NONE);

	private var disposed:Bool = false;
	/** Where a bitmap is drawn and its edges repeated on the way to the page, as large as the largest that was. */
	private var staging:BitmapData;
	private var pagePacker:ShelfAtlasPacker;
	private var assignedFamily:TextureArrayFamily;
	/** What the entries added from textures were taken from, so a picture that has a second name is packed once. */
	private var sources:IntMap<Array<DynamicTextureAtlasSource>> = new IntMap();
	/** Where on the page the pixels of each entry lie. Entries that share them have the same one. */
	private var places:Map<String, DynamicTextureAtlasPlace> = new Map();
	/** The same places, each once, the tallest first. */
	private var placesInOrder:Array<DynamicTextureAtlasPlace> = [];
	/** The places of entries that are still being written (`beginPixels`), in pixels. */
	private var preparing:Array<Rectangle> = [];

	/** Assigned array-family layer, or `-1` when not using texture arrays. */
	public var arrayLayer(default, null):Int = -1;
	/** Resolved build mode used by this dynamic atlas page. */
	public var buildMode(default, null):DynamicTextureAtlasBuildMode;
	/** How much of the page its entries take, each with its padding: `0` for an empty page, `1` for a full one. */
	public var occupancy(get, never):Float;
	/** Construction options controlling page size, padding, and update mode. */
	public var options(default, null):DynamicTextureAtlasOptions;
	/** Runtime used by GPU-backed atlas pages, when available. */
	public var runtime(default, null):GraphaxeRuntime;

	public function new(?runtime:GraphaxeRuntime, ?options:DynamicTextureAtlasOptions)
	{
		this.runtime = runtime;
		this.options = options != null ? options.clone() : new DynamicTextureAtlasOptions();
		this.buildMode = resolveBuildMode();
		validateConfiguration();
		var texture = createPageTexture();
		super(texture);
		pagePacker = new ShelfAtlasPacker(this.options.pageWidth, this.options.pageHeight);
	}

	public function addBitmapData(name:String, bitmapData:BitmapData):Texture
	{
		ensureActive();
		requireUniqueName(name);
		if (bitmapData == null) throw new ArgumentError("DynamicTextureAtlas.addBitmapData requires BitmapData.");
		if (bitmapData.width <= 0 || bitmapData.height <= 0)
		{
			throw new ArgumentError("DynamicTextureAtlas bitmap data must have positive dimensions.");
		}
		var placement = reserve(bitmapData.width, bitmapData.height);
		writeBitmapData(bitmapData, placement);
		addPlaced(name, new DynamicTextureAtlasPlace(placement));
		return getTexture(name);
	}

	/** Packs raw RGBA without an alpha conversion round-trip. CPU pages only. */
	public function addPixels(name:String, width:Int, height:Int, bytes:haxe.io.Bytes, premultipliedAlpha:Bool):Texture {
		ensureActive(); requireUniqueName(name); validatePixels(width,height,bytes,premultipliedAlpha);
		var placement=reserve(width,height); writePixels(placement,bytes); addPlaced(name,new DynamicTextureAtlasPlace(placement)); return getTexture(name);
	}
	/** Reserve first, then fill bounded extruded row spans. Keep the page unpublished until done. */
	public function beginPixels(name:String,width:Int,height:Int,bytes:haxe.io.Bytes,premultipliedAlpha:Bool):TextureAtlasPixelPreparation {
		ensureActive();requireUniqueName(name);validatePixels(width,height,bytes,premultipliedAlpha);
		var region=reserve(width,height);addPlaced(name,new DynamicTextureAtlasPlace(region));preparing.push(region);
		return new TextureAtlasPixelPreparation(this,getTexture(name),region,bytes);
	}
	private function endPreparation(region:Rectangle):Void preparing.remove(region);
	private function isBeingWritten():Bool return preparing.length > 0;
	private function writePreparedRows(x:Int,y:Int,width:Int,height:Int,bytes:haxe.io.Bytes):Void {
		ensureActive();
		texture.data.__updatePixelRegion(x,y,width,height,bytes);
	}
	/** Same-sized raw update preserves page/entry placement and extrudes edge texels. */
	public function updatePixels(name:String,width:Int,height:Int,bytes:haxe.io.Bytes,premultipliedAlpha:Bool):Void {
		ensureActive(); validatePixels(width,height,bytes,premultipliedAlpha);
		var region=getRegion(name), scale=options.scale;
		if(region==null || region.width*scale!=width || region.height*scale!=height)
			throw new ArgumentError("Raw atlas updates require an existing same-sized entry.");
		detachSource(name);
		writePixels(new Rectangle(region.x*scale,region.y*scale,width,height),bytes);
	}
	private function validatePixels(width:Int,height:Int,bytes:haxe.io.Bytes,pma:Bool):Void {
		if(buildMode!=CPU || width<=0 || height<=0 || bytes==null || bytes.length!=width*height*4
			|| pma!=texture.data.premultipliedAlpha)
			throw new ArgumentError("Raw packing requires CPU RGBA bytes matching the page alpha representation.");
	}
	private function writePixels(region:Rectangle, bytes:haxe.io.Bytes):Void
	{
		texture.data.__writeWithEdge(Std.int(region.x), Std.int(region.y), Std.int(region.width), Std.int(region.height), bytes, options.padding);
	}

	/** Replaces a same-sized CPU entry without moving it or changing its page payload identity. */
	public function updateBitmapData(name:String, bitmapData:BitmapData):Texture
	{
		return updateBitmapDataRegion(name, bitmapData, bitmapData != null ? bitmapData.rect : null);
	}

	/** Replaces only an entry-local dirty rectangle, preserving neighboring pixels and handles. */
	public function updateBitmapDataRegion(name:String, bitmapData:BitmapData, dirty:Rectangle):Texture
	{
		ensureActive();
		var region = getRegion(name);
		if (region == null || bitmapData == null) throw new ArgumentError("DynamicTextureAtlas.updateBitmapData requires an existing entry and bitmap.");
		if (buildMode != CPU) throw new StateError("In-place bitmap replacement currently requires a CPU atlas.");
		if (getRotation(name) || getFlipX(name) || getFlipY(name) || getFrame(name) != null
			|| bitmapData.width != Math.round(region.width * options.scale)
			|| bitmapData.height != Math.round(region.height * options.scale))
			throw new ArgumentError("In-place replacement requires an untrimmed, unrotated entry of identical native dimensions.");
		detachSource(name);
		if (dirty == null || dirty.x != Math.floor(dirty.x) || dirty.y != Math.floor(dirty.y)
			|| dirty.width != Math.floor(dirty.width) || dirty.height != Math.floor(dirty.height)
			|| dirty.x < 0 || dirty.y < 0 || dirty.width <= 0 || dirty.height <= 0
			|| dirty.right > bitmapData.width || dirty.bottom > bitmapData.height)
			throw new ArgumentError("Dirty rectangle must be an integer region inside the source bitmap.");
		var x = Std.int(region.x * options.scale), y = Std.int(region.y * options.scale), padding = options.padding;
		prepareStaging(bitmapData.width + padding * 2, bitmapData.height + padding * 2);
		// Refresh extrusion only when an outer source edge changed; never overwrite a neighbor.
		var left = dirty.x == 0 ? options.padding : 0, top = dirty.y == 0 ? options.padding : 0;
		var right = dirty.right == bitmapData.width ? options.padding : 0, bottom = dirty.bottom == bitmapData.height ? options.padding : 0;
		var upload:Rectangle;
		if (left+top+right+bottom > 0) {
			// Boundary edits also affect extrusion; replace the complete block atomically.
			AtlasBitmapTools.blitBitmapData(staging,bitmapData,padding,padding,padding);
			upload = new Rectangle(0,0,bitmapData.width+2*padding,bitmapData.height+2*padding);
		} else {
			staging.copyPixels(bitmapData,dirty,new gx.math.Point(padding+dirty.x,padding+dirty.y),false);
			upload = new Rectangle(padding+dirty.x,padding+dirty.y,dirty.width,dirty.height);
		}
		sendStaging(upload,x-padding,y-padding);
		return getTexture(name);
	}

	/**
	 * Packs a texture's own pixels under `name`: a cropped texture takes the space it is cropped to and keeps its frame, and
	 * a view into a sheet takes only its part. A second name for pixels already packed (a mirror image, say, or the same
	 * picture with another crop) shares their space.
	 */
	public function addTexture(name:String, texture:Texture):Texture
	{
		ensureActive();
		requireUniqueName(name);
		if (texture == null) throw new ArgumentError("DynamicTextureAtlas.addTexture requires a Texture.");
		texture.__settle();
		if (Math.abs(texture.scale - options.scale) > 0.00001)
		{
			throw new ArgumentError("DynamicTextureAtlas texture scale " + texture.scale + " does not match atlas scale " + options.scale + ".");
		}
		if (buildMode == DynamicTextureAtlasBuildMode.CPU && texture.data != null && texture.data.isCompressed())
		{
			throw new ArgumentError("DynamicTextureAtlas CPU mode cannot pack compressed textures. Use GPU mode or promote them to whole pages in a book instead.");
		}
		var shared = findShared(texture);
		if (shared == null)
		{
			// The pixels as they are stored: what is drawn from them (frame, turn and mirroring) stays with the name
			var stored = new SubTexture(texture.data, texture.region);
			var placement = reserve(pixelSize(texture.region.width), pixelSize(texture.region.height));
			writeTexture(stored, placement);
			shared = new DynamicTextureAtlasSource(texture);
			shared.place = new DynamicTextureAtlasPlace(placement);
			shared.place.source = shared;
			file(shared);
		}
		addPlaced(name, shared.place, texture.frame, texture.rotated, texture.flipX, texture.flipY);
		return getTexture(name);
	}

	public override function getTexture(name:String):Texture
	{
		if (texture == null) return null;
		var region = getRegion(name);
		return createPageTextureView(texture, region, getFrame(name), getRotation(name), getFlipX(name), getFlipY(name));
	}

	/** Whether `texture` can be added without taking any more of the page: its pixels are already on it. */
	@:allow(gx.textures.TextureTree)
	private function holds(texture:Texture):Bool
	{
		return findShared(texture) != null;
	}

	private function findShared(texture:Texture):DynamicTextureAtlasSource
	{
		// What is drawn into a render target can change unannounced, so a copy of one is only ever of that moment
		if (texture == null || texture.data == null || texture.data.isRenderTarget()) return null;
		var peers = sources.get(texture.data.__serial);
		if (peers != null) for (peer in peers) if (peer.matches(texture)) return peer;
		return null;
	}

	private inline function pixelSize(logical:Float):Int
	{
		// A whole number of pixels divided by the scale can come back a hair over it
		return Std.int(Math.ceil(logical * options.scale - 0.0001));
	}

	public function canFit(width:Int, height:Int):Bool
	{
		ensureActive();
		return width > 0 && height > 0 && pagePacker != null && pagePacker.canFit(width, height, options.padding);
	}

	private function get_occupancy():Float
	{
		return pagePacker != null ? pagePacker.usedArea / (options.pageWidth * options.pageHeight) : 0.0;
	}

	public function clear():Void
	{
		ensureActive();
		disposePageResources(true);
		createReplacementPage();
		@:privateAccess __clearRegions();
		sources = new IntMap();
		places = new Map();
		placesInOrder = [];
		preparing = [];
	}

	/**
	 * Packs the page anew, so that the room its entries left behind is in one piece.
	 *
	 * @return Whether any entry moved. A page so full that its entries only fit where they are is left as it is, and so is one
	 * with an entry that is still being written.
	 */
	public function compact():Bool
	{
		ensureActive();
		if (isBeingWritten()) return false;
		var snapshots = captureRegionSnapshots();
		if (snapshots.length == 0)
		{
			clear();
			return false;
		}
		var packer = new ShelfAtlasPacker(options.pageWidth, options.pageHeight);
		var placements = planCompaction(snapshots, packer);
		if (placements == null) return false;
		var changed = false;
		for (index in 0...snapshots.length)
			if (placements[index] != null && !rectEquals(snapshots[index].region, logicalRegionFor(placements[index]))) changed = true;
		// Every picture is where it would go, and whoever holds the page can keep it
		if (!changed) return false;

		var previousTexture = texture;
		createReplacementPage();
		pagePacker = packer;
		@:privateAccess __clearRegions();
		var previousPlaces = places;
		places = new Map();
		placesInOrder = [];

		// Names that share pixels have the same rectangle, and sort next to each other
		var movedFrom:Rectangle = null;
		var place:DynamicTextureAtlasPlace = null;
		for (index in 0...snapshots.length)
		{
			var snapshot = snapshots[index];
			if (movedFrom == null || !rectEquals(movedFrom, snapshot.region))
			{
				movedFrom = snapshot.region;
				var sourceTexture = createPageTextureView(previousTexture, snapshot.region);
				var placement = placements[index];
				writeTexture(sourceTexture, placement);
				sourceTexture.dispose();
				place = new DynamicTextureAtlasPlace(placement);
				var previous = previousPlaces.get(snapshot.name);
				if (previous != null && previous.source != null)
				{
					place.source = previous.source;
					place.source.place = place;
				}
			}
			addPlaced(snapshot.name, place, snapshot.frame, snapshot.rotated, snapshot.flipX, snapshot.flipY);
		}

		previousTexture.dispose();
		return true;
	}

	/** Where each of `snapshots` goes when the page is packed anew by `packer`, tallest first, or null if they don't all fit. */
	private function planCompaction(snapshots:Array<DynamicTextureAtlasRegionSnapshot>, packer:ShelfAtlasPacker):Array<Rectangle>
	{
		var order:Array<Int> = [];
		for (index in 0...snapshots.length)
			if (index == 0 || !rectEquals(snapshots[index].region, snapshots[index - 1].region)) order.push(index);
		order.sort((left, right) ->
		{
			var a = snapshots[left].region, b = snapshots[right].region;
			return a.height != b.height ? (a.height > b.height ? -1 : 1) : a.width != b.width ? (a.width > b.width ? -1 : 1) : left - right;
		});
		var placements:Array<Rectangle> = [for (_ in snapshots) null];
		for (index in order)
		{
			var region = snapshots[index].region;
			var placement = packer.reserve(pixelSize(region.width), pixelSize(region.height), options.padding);
			if (placement == null) return null;
			placements[index] = placement;
		}
		return placements;
	}

	/** Has `name` be for a part of the page. An entry that had the name goes, with the space it took if no other has the same. */
	public override function addRegion(name:String, region:Rectangle, ?frame:Rectangle, rotated:Bool = false, flipX:Bool = false, flipY:Bool = false):Void
	{
		leavePlace(name);
		super.addRegion(name, region, frame, rotated, flipX, flipY);
	}

	public override function removeRegion(name:String):Void
	{
		super.removeRegion(name);
		leavePlace(name);
	}

	public function evict(name:String, shouldCompact:Bool = false):Bool
	{
		ensureActive();
		if (name == null || getRegion(name) == null) return false;
		removeRegion(name);
		// An empty page has nothing to compact, and is as good as a new one: what is drawn on it is written over
		if (shouldCompact && getNames().length > 0)
		{
			compact();
		}
		return true;
	}

	public override function assignArrayFamily(family:TextureArrayFamily, layer:Int = -1):DynamicTextureAtlas
	{
		assignedFamily = family;
		arrayLayer = layer;
		super.assignArrayFamily(family, layer);
		if (texture != null && texture.data != null)
		{
			arrayLayer = texture.data.arrayFamilyLayer;
		}
		return this;
	}

	public override function dispose():Void
	{
		if (disposed) return;
		disposePageResources(false);
		sources = new IntMap();
		places = new Map();
		placesInOrder = [];
		assignedFamily = null;
		arrayLayer = -1;
		runtime = null;
		disposed = true;
		super.dispose();
	}

	private inline function ensureActive():Void
	{
		if (disposed) throw new StateError("DynamicTextureAtlas has been disposed.");
	}

	private function createPageTexture():Texture
	{
		return switch (buildMode)
		{
			case CPU:
				var bytes=haxe.io.Bytes.alloc(options.pageWidth*options.pageHeight*4);
				var cpuTexture=Texture.fromPixels(options.pageWidth,options.pageHeight,bytes,new TextureOptions(options.scale,false,options.premultipliedAlpha));
				// Where only pictures with an edge round them are drawn from, what is empty needn't be sent
				if (options.padding > 0) @:privateAccess cpuTexture.data.__startBlank();
				applyArrayFamily(cpuTexture);
				cpuTexture;

			case GPU:
				var gpuTexture = Texture.empty(options.pageWidth, options.pageHeight, false, false, options.scale);
				applyArrayFamily(gpuTexture);
				gpuTexture;

			case AUTO:
				throw new StateError("DynamicTextureAtlas page build mode was not resolved.");
		};
	}

	private function createReplacementPage():Void
	{
		var replacement = createPageTexture();
		@:privateAccess __replaceTexture(replacement);
		pagePacker = new ShelfAtlasPacker(options.pageWidth, options.pageHeight);
	}

	private function disposePageResources(disposeTexture:Bool):Void
	{
		if (disposeTexture && texture != null)
		{
			texture.dispose();
		}
		if (staging != null)
		{
			staging.dispose();
			staging = null;
		}
		pagePacker = null;
	}

	private function logicalRegionFor(pixelRegion:Rectangle):Rectangle
	{
		return new Rectangle(pixelRegion.x / options.scale, pixelRegion.y / options.scale, pixelRegion.width / options.scale, pixelRegion.height / options.scale);
	}

	private function addPlaced(name:String, place:DynamicTextureAtlasPlace, ?frame:Rectangle, rotated:Bool = false, flipX:Bool = false, flipY:Bool = false):Void
	{
		addRegion(name, logicalRegionFor(place.getRegion()), frame, rotated, flipX, flipY);
		if (place.names.push(name) == 1) placesInOrder.insert(findOrder(place), place);
		places.set(name, place);
	}

	/** The space is free once the last name for its pixels goes. */
	private function leavePlace(name:String):Void
	{
		var place = places.get(name);
		if (place == null) return;
		places.remove(name);
		place.names.remove(name);
		if (place.names.length > 0) return;
		placesInOrder.splice(findOrder(place), 1);
		forgetSource(place);
		for (region in preparing) if (region.x == place.x && region.y == place.y)
		{
			preparing.remove(region);
			break;
		}
		if (pagePacker == null || !pagePacker.release(place.getRegion(), options.padding))
			throw new StateError("DynamicTextureAtlas failed to release packed space for `" + name + "`.");
	}

	/** Where its entries lie, the tallest first. */
	private function getPlaces():Array<DynamicTextureAtlasPlace> return placesInOrder.copy();

	/** Where `place` is among them, or would be. */
	private function findOrder(place:DynamicTextureAtlasPlace):Int
	{
		var low = 0, high = placesInOrder.length;
		while (low < high)
		{
			var middle = (low + high) >> 1;
			if (placesInOrder[middle].comesBefore(place)) low = middle + 1;
			else high = middle;
		}
		return low;
	}

	/** Whether anything still lies there. */
	private function holdsPlace(place:DynamicTextureAtlasPlace):Bool
	{
		return place.names.length > 0 && places.get(place.names[0]) == place;
	}

	/** Lets another page of the same kind have what lies at `place`, whose pixels were copied to `to` on it. @return The names it has. */
	private function giveTo(other:DynamicTextureAtlas, place:DynamicTextureAtlasPlace, to:Rectangle):Array<String>
	{
		var names = place.names.copy(), moved = new DynamicTextureAtlasPlace(to), source = place.source;
		for (name in names) other.addPlaced(name, moved, getFrame(name), getRotation(name), getFlipX(name), getFlipY(name));
		if (source != null)
		{
			forgetSource(place);
			moved.source = source;
			source.place = moved;
			other.file(source);
		}
		for (name in names) removeRegion(name);
		return names;
	}

	/** An entry about to get pixels of its own can't share them, and is no longer a copy of what it was added from. */
	private function detachSource(name:String):Void
	{
		var place = places.get(name);
		if (place == null) return;
		for (other in place.names) if (other != name)
			throw new ArgumentError("DynamicTextureAtlas can't change `" + name + "` alone: `" + other + "` shares its pixels.");
		forgetSource(place);
	}

	private function file(source:DynamicTextureAtlasSource):Void
	{
		var peers = sources.get(source.serial);
		if (peers == null) sources.set(source.serial, peers = []);
		peers.push(source);
	}

	private function forgetSource(place:DynamicTextureAtlasPlace):Void
	{
		var source = place.source;
		if (source == null) return;
		place.source = null;
		var peers = sources.get(source.serial);
		if (peers == null) return;
		peers.remove(source);
		if (peers.length == 0) sources.remove(source.serial);
	}

	private function createPageTextureView(pageTexture:Texture, region:Rectangle, ?frame:Rectangle, rotated:Bool = false, flipX:Bool = false,
			flipY:Bool = false):Texture
	{
		if (pageTexture == null || region == null) return null;
		return switch (buildMode)
		{
			case CPU:
				Texture.fromTexture(pageTexture, region, frame, rotated, flipX, flipY);

			case GPU:
				Texture.fromTopLeftPageRegion(pageTexture, region, frame, rotated, flipX, flipY);

			case AUTO:
				throw new StateError("DynamicTextureAtlas page build mode was not resolved.");
		}
	}

	private function captureRegionSnapshots():Array<DynamicTextureAtlasRegionSnapshot>
	{
		var snapshots:Array<DynamicTextureAtlasRegionSnapshot> = [];
		for (name in getNames())
		{
			var region = getRegion(name);
			if (region == null) continue;
			snapshots.push(new DynamicTextureAtlasRegionSnapshot(name, region, getFrame(name), getRotation(name), getFlipX(name), getFlipY(name)));
		}
		snapshots.sort(function(left:DynamicTextureAtlasRegionSnapshot, right:DynamicTextureAtlasRegionSnapshot):Int
		{
			if (left.region.y < right.region.y) return -1;
			if (left.region.y > right.region.y) return 1;
			if (left.region.x < right.region.x) return -1;
			if (left.region.x > right.region.x) return 1;
			return 0;
		});
		return snapshots;
	}

	private static function rectEquals(left:Rectangle, right:Rectangle):Bool
	{
		if (left == null || right == null) return left == right;
		return Math.abs(left.x - right.x) <= 0.00001
			&& Math.abs(left.y - right.y) <= 0.00001
			&& Math.abs(left.width - right.width) <= 0.00001
			&& Math.abs(left.height - right.height) <= 0.00001;
	}

	private function reserve(width:Int, height:Int):Rectangle
	{
		if (!canFit(width, height))
		{
			throw new ArgumentError("DynamicTextureAtlas entry does not fit the configured page size.");
		}
		var placement = pagePacker.reserve(width, height, options.padding);
		if (placement == null)
		{
			throw new StateError("DynamicTextureAtlas failed to reserve space for a texture that should fit the page.");
		}
		return placement;
	}

	private function requireUniqueName(name:String):Void
	{
		if (name == null || name.length == 0) throw new ArgumentError("DynamicTextureAtlas entry name must not be empty.");
		if (getRegion(name) != null) throw new ArgumentError("DynamicTextureAtlas already contains `" + name + "`.");
	}

	private function resolveBuildMode():DynamicTextureAtlasBuildMode
	{
		return switch (options.buildMode)
		{
			case CPU: DynamicTextureAtlasBuildMode.CPU;
			case GPU: DynamicTextureAtlasBuildMode.GPU;
			case AUTO: DynamicTextureAtlasBuildMode.CPU;
		}
	}

	private function validateConfiguration():Void
	{
		if (buildMode == DynamicTextureAtlasBuildMode.GPU && runtime == null)
		{
			throw new StateError("DynamicTextureAtlas GPU mode requires a live GraphaxeRuntime.");
		}
	}

	private function writeBitmapData(bitmapData:BitmapData, placement:Rectangle):Void
	{
		switch (buildMode)
		{
			case CPU:
				writeStaged(bitmapData, placement);

			case GPU:
				var sourceTexture = Texture.fromBitmapData(bitmapData, false, false, options.scale);
				var sourceError:Dynamic = null;
				try
				{
					drawTexture(sourceTexture, placement.x / options.scale, placement.y / options.scale);
				}
				catch (error:Dynamic)
				{
					sourceError = error;
				}
				sourceTexture.dispose();
				if (sourceError != null) throw sourceError;

			case AUTO:
				throw new StateError("DynamicTextureAtlas page build mode was not resolved.");
		}
	}

	private function writeTexture(sourceTexture:Texture, placement:Rectangle):Void
	{
		switch (buildMode)
		{
			case CPU:
				if (sourceTexture.data != null && sourceTexture.data.isCompressed())
				{
					throw new ArgumentError("DynamicTextureAtlas CPU mode cannot pack compressed textures. Use GPU mode or promote them to whole pages in a book instead.");
				}
				// Pixels already in memory, in the page's alpha, are copied as they are; others go through a bitmap
				var data = sourceTexture.data;
				if (data != null && data.pixels != null && !data.isRenderTarget() && data.premultipliedAlpha == texture.data.premultipliedAlpha)
				{
					var scale = options.scale;
					var x = Math.round(sourceTexture.region.x * scale), y = Math.round(sourceTexture.region.y * scale);
					var within = x >= 0 && y >= 0 && x + placement.width <= data.width && y + placement.height <= data.height;
					if (within)
					{
						writePixels(placement, @:privateAccess data.__pixelRegionBytes(new Rectangle(x, y, placement.width, placement.height)));
						return;
					}
				}
				var bitmapData = sourceTexture.toBitmapData();
				var bitmapError:Dynamic = null;
				try
				{
					writeStaged(bitmapData, placement);
				}
				catch (error:Dynamic)
				{
					bitmapError = error;
				}
				bitmapData.dispose();
				if (bitmapError != null) throw bitmapError;

			case GPU:
				drawTexture(sourceTexture, placement.x / options.scale, placement.y / options.scale);

			case AUTO:
				throw new StateError("DynamicTextureAtlas page build mode was not resolved.");
		}
	}

	private function applyArrayFamily(texture:Texture):Void
	{
		if (assignedFamily != null && texture != null)
		{
			texture.assignArrayFamily(assignedFamily, arrayLayer);
			if (texture.data != null) arrayLayer = texture.data.arrayFamilyLayer;
		}
	}

	private function drawTexture(sourceTexture:Texture, x:Float, y:Float):Void
	{
		if (runtime == null || texture == null)
		{
			throw new StateError("DynamicTextureAtlas GPU page requires a live destination texture and runtime.");
		}
		runtime.drawTextureToTextureInline(texture, sourceTexture, x, y, ATLAS_NEAREST_SAMPLER);
		drawTexturePadding(sourceTexture, x, y);
	}

	private function drawTexturePadding(sourceTexture:Texture, x:Float, y:Float):Void
	{
		if (sourceTexture == null || options.padding <= 0) return;

		var pixelSize = options.scale > 0.0 ? 1.0 / options.scale : 1.0;
		var sourceWidth = sourceTexture.width;
		var sourceHeight = sourceTexture.height;
		if (sourceWidth <= 0.0 || sourceHeight <= 0.0) return;

		var clampedPixelWidth = sourceWidth < pixelSize ? sourceWidth : pixelSize;
		var clampedPixelHeight = sourceHeight < pixelSize ? sourceHeight : pixelSize;
		var rightX = sourceWidth - clampedPixelWidth;
		var bottomY = sourceHeight - clampedPixelHeight;

		var leftEdge = Texture.fromTexture(sourceTexture, new Rectangle(0.0, 0.0, clampedPixelWidth, sourceHeight));
		var rightEdge = Texture.fromTexture(sourceTexture, new Rectangle(rightX, 0.0, clampedPixelWidth, sourceHeight));
		var topEdge = Texture.fromTexture(sourceTexture, new Rectangle(0.0, 0.0, sourceWidth, clampedPixelHeight));
		var bottomEdge = Texture.fromTexture(sourceTexture, new Rectangle(0.0, bottomY, sourceWidth, clampedPixelHeight));
		var topLeft = Texture.fromTexture(sourceTexture, new Rectangle(0.0, 0.0, clampedPixelWidth, clampedPixelHeight));
		var topRight = Texture.fromTexture(sourceTexture, new Rectangle(rightX, 0.0, clampedPixelWidth, clampedPixelHeight));
		var bottomLeft = Texture.fromTexture(sourceTexture, new Rectangle(0.0, bottomY, clampedPixelWidth, clampedPixelHeight));
		var bottomRight = Texture.fromTexture(sourceTexture, new Rectangle(rightX, bottomY, clampedPixelWidth, clampedPixelHeight));

		var drawError:Dynamic = null;
		try
		{
			for (offset in 1...(options.padding + 1))
			{
				var delta = offset * pixelSize;
				runtime.drawTextureToTextureInline(texture, leftEdge, x - delta, y, ATLAS_NEAREST_SAMPLER);
				runtime.drawTextureToTextureInline(texture, rightEdge, x + sourceWidth - clampedPixelWidth + delta, y, ATLAS_NEAREST_SAMPLER);
				runtime.drawTextureToTextureInline(texture, topEdge, x, y - delta, ATLAS_NEAREST_SAMPLER);
				runtime.drawTextureToTextureInline(texture, bottomEdge, x, y + sourceHeight - clampedPixelHeight + delta, ATLAS_NEAREST_SAMPLER);
			}

			for (offsetX in 1...(options.padding + 1))
			{
				var deltaX = offsetX * pixelSize;
				for (offsetY in 1...(options.padding + 1))
				{
					var deltaY = offsetY * pixelSize;
					runtime.drawTextureToTextureInline(texture, topLeft, x - deltaX, y - deltaY, ATLAS_NEAREST_SAMPLER);
					runtime.drawTextureToTextureInline(texture, topRight, x + sourceWidth - clampedPixelWidth + deltaX, y - deltaY, ATLAS_NEAREST_SAMPLER);
					runtime.drawTextureToTextureInline(texture, bottomLeft, x - deltaX, y + sourceHeight - clampedPixelHeight + deltaY, ATLAS_NEAREST_SAMPLER);
					runtime.drawTextureToTextureInline(texture, bottomRight, x + sourceWidth - clampedPixelWidth + deltaX, y + sourceHeight - clampedPixelHeight + deltaY,
						ATLAS_NEAREST_SAMPLER);
				}
			}
		}
		catch (error:Dynamic)
		{
			drawError = error;
		}

		leftEdge.dispose();
		rightEdge.dispose();
		topEdge.dispose();
		bottomEdge.dispose();
		topLeft.dispose();
		topRight.dispose();
		bottomLeft.dispose();
		bottomRight.dispose();

		if (drawError != null) throw drawError;
	}

	private function writeStaged(bitmapData:BitmapData, placement:Rectangle):Void
	{
		var padding = options.padding, width = bitmapData.width + padding * 2, height = bitmapData.height + padding * 2;
		prepareStaging(width, height);
		AtlasBitmapTools.blitBitmapData(staging, bitmapData, padding, padding, padding);
		sendStaging(new Rectangle(0, 0, width, height), Std.int(placement.x) - padding, Std.int(placement.y) - padding);
	}

	private function prepareStaging(width:Int, height:Int):Void
	{
		if (staging != null && staging.width >= width && staging.height >= height) return;
		if (staging != null)
		{
			if (staging.width > width) width = staging.width;
			if (staging.height > height) height = staging.height;
			staging.dispose();
		}
		staging = BitmapData.fromBytes(width, height, haxe.io.Bytes.alloc(width * height * 4), true, options.premultipliedAlpha);
	}

	/** Puts `part` of what was staged on the page, whose (`x`, `y`) is the staging's corner: only that is sent to the graphics card. */
	private function sendStaging(part:Rectangle, x:Int, y:Int):Void
	{
		var width = Std.int(part.width), height = Std.int(part.height), bytes:haxe.io.Bytes;
		if (staging.premultipliedAlpha)
		{
			var from = staging.image.buffer.data.toBytes();
			bytes = haxe.io.Bytes.alloc(width * height * 4);
			for (row in 0...height) bytes.blit(row * width * 4, from, ((Std.int(part.y) + row) * staging.width + Std.int(part.x)) * 4, width * 4);
		}
		else bytes = staging.getPixels(part);
		texture.data.__updatePixelRegion(x + Std.int(part.x), y + Std.int(part.y), width, height, bytes);
	}
}

private class DynamicTextureAtlasRegionSnapshot
{
	public var flipX:Bool;
	public var flipY:Bool;
	public var frame:Rectangle;
	public var name:String;
	public var region:Rectangle;
	public var rotated:Bool;

	public function new(name:String, region:Rectangle, frame:Rectangle, rotated:Bool, flipX:Bool, flipY:Bool)
	{
		this.flipX = flipX;
		this.flipY = flipY;
		this.name = name;
		this.region = region != null ? region.clone() : null;
		this.frame = frame != null ? frame.clone() : null;
		this.rotated = rotated;
	}
}
