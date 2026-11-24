package gx.textures;

import gx.display.BitmapData;
import gx.errors.ArgumentError;
import gx.errors.StateError;
import gx.math.Rectangle;
import gx.runtime.GraphaxeRuntime;
import gx.rendering.SamplerState;
import gx.textures._internal.AtlasBitmapTools;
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
	private var pageBitmapData:BitmapData;
	private var pagePacker:ShelfAtlasPacker;
	private var assignedFamily:TextureArrayFamily;
	/** What the entries added from textures were taken from, so a picture that has a second name is packed once. */
	private var sources:IntMap<Array<DynamicTextureAtlasSource>> = new IntMap();

	/** Assigned array-family layer, or `-1` when not using texture arrays. */
	public var arrayLayer(default, null):Int = -1;
	/** Resolved build mode used by this dynamic atlas page. */
	public var buildMode(default, null):DynamicTextureAtlasBuildMode;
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
		addRegion(name, logicalRegionFor(placement));
		return getTexture(name);
	}

	/** Packs raw RGBA without an alpha conversion round-trip. CPU pages only. */
	public function addPixels(name:String, width:Int, height:Int, bytes:haxe.io.Bytes, premultipliedAlpha:Bool):Texture {
		ensureActive(); requireUniqueName(name); validatePixels(width,height,bytes,premultipliedAlpha);
		var placement=reserve(width,height); writePixels(placement,bytes); addRegion(name,logicalRegionFor(placement)); return getTexture(name);
	}
	/** Reserve first, then fill bounded extruded row spans. Keep the page unpublished until done. */
	public function beginPixels(name:String,width:Int,height:Int,bytes:haxe.io.Bytes,premultipliedAlpha:Bool):TextureAtlasPixelPreparation {
		ensureActive();requireUniqueName(name);validatePixels(width,height,bytes,premultipliedAlpha);
		var region=reserve(width,height);addRegion(name,logicalRegionFor(region));
		return new TextureAtlasPixelPreparation(this,getTexture(name),region,bytes);
	}
	private function writePreparedRows(x:Int,y:Int,width:Int,height:Int,bytes:haxe.io.Bytes):Void {
		ensureActive();var pageBytes=pageBitmapData.image.buffer.data.toBytes();
		for(row in 0...height)pageBytes.blit(((y+row)*options.pageWidth+x)*4,bytes,row*width*4,width*4);
		texture.data.__updatePixelRegion(x,y,width,height,bytes);
	}
	/** Same-sized raw update preserves page/entry placement and extrudes edge texels. */
	public function updatePixels(name:String,width:Int,height:Int,bytes:haxe.io.Bytes,premultipliedAlpha:Bool):Void {
		ensureActive(); validatePixels(width,height,bytes,premultipliedAlpha);
		var region=getRegion(name), scale=options.scale;
		if(region==null || region.width*scale!=width || region.height*scale!=height)
			throw new ArgumentError("Raw atlas updates require an existing same-sized entry.");
		detachSource(name, region);
		writePixels(new Rectangle(region.x*scale,region.y*scale,width,height),bytes);
	}
	private function validatePixels(width:Int,height:Int,bytes:haxe.io.Bytes,pma:Bool):Void {
		if(buildMode!=CPU || width<=0 || height<=0 || bytes==null || bytes.length!=width*height*4
			|| pma!=texture.data.premultipliedAlpha)
			throw new ArgumentError("Raw packing requires CPU RGBA bytes matching the page alpha representation.");
	}
	private function writePixels(region:Rectangle,bytes:haxe.io.Bytes):Void {
		var width=Std.int(region.width),height=Std.int(region.height),padding=options.padding;
		var uploadWidth=width+padding*2,uploadHeight=height+padding*2;
		var upload=haxe.io.Bytes.alloc(uploadWidth*uploadHeight*4), pageBytes=pageBitmapData.image.buffer.data.toBytes();
		var stride=uploadWidth*4;
		// Bulk row copies: only the narrow extrusion perimeter needs repeated texels.
		for(y in 0...height) {
			var row=(y+padding)*stride; upload.blit(row+padding*4,bytes,y*width*4,width*4);
			for(x in 0...padding) {
				upload.blit(row+x*4,bytes,y*width*4,4);
				upload.blit(row+(padding+width+x)*4,bytes,(y*width+width-1)*4,4);
			}
		}
		for(y in 0...padding) {
			upload.blit(y*stride,upload,padding*stride,stride);
			upload.blit((padding+height+y)*stride,upload,(padding+height-1)*stride,stride);
		}
		for(y in 0...uploadHeight) {
			var page=((Std.int(region.y)-padding+y)*options.pageWidth+Std.int(region.x)-padding)*4;
			pageBytes.blit(page,upload,y*stride,stride);
		}
		texture.data.__updatePixelRegion(Std.int(region.x)-padding,Std.int(region.y)-padding,uploadWidth,uploadHeight,upload);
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
		detachSource(name, region);
		if (dirty == null || dirty.x != Math.floor(dirty.x) || dirty.y != Math.floor(dirty.y)
			|| dirty.width != Math.floor(dirty.width) || dirty.height != Math.floor(dirty.height)
			|| dirty.x < 0 || dirty.y < 0 || dirty.width <= 0 || dirty.height <= 0
			|| dirty.right > bitmapData.width || dirty.bottom > bitmapData.height)
			throw new ArgumentError("Dirty rectangle must be an integer region inside the source bitmap.");
		var x = Std.int(region.x * options.scale), y = Std.int(region.y * options.scale);
		pageBitmapData.copyPixels(bitmapData,dirty,new gx.math.Point(x+dirty.x,y+dirty.y),false);
		// Refresh extrusion only when an outer source edge changed; never overwrite a neighbor.
		var left = dirty.x == 0 ? options.padding : 0, top = dirty.y == 0 ? options.padding : 0;
		var right = dirty.right == bitmapData.width ? options.padding : 0, bottom = dirty.bottom == bitmapData.height ? options.padding : 0;
		var upload:Rectangle;
		if (left+top+right+bottom > 0) {
			// Boundary edits also affect extrusion; replace the complete block atomically.
			AtlasBitmapTools.blitBitmapData(pageBitmapData,bitmapData,x,y,options.padding);
			upload = new Rectangle(x-options.padding,y-options.padding,bitmapData.width+2*options.padding,bitmapData.height+2*options.padding);
		} else upload = new Rectangle(x+dirty.x,y+dirty.y,dirty.width,dirty.height);
		texture.data.__updatePixelRegion(Std.int(upload.x),Std.int(upload.y),Std.int(upload.width),Std.int(upload.height),pagePixels(upload));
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
			shared = new DynamicTextureAtlasSource(texture, logicalRegionFor(placement));
			var peers = sources.get(texture.data.__serial);
			if (peers == null) sources.set(texture.data.__serial, peers = []);
			peers.push(shared);
		}
		addRegion(name, shared.placement.clone(), texture.frame, texture.rotated, texture.flipX, texture.flipY);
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
		var peers = texture != null && texture.data != null ? sources.get(texture.data.__serial) : null;
		if (peers != null) for (peer in peers) if (peer.matches(texture)) return peer;
		return null;
	}

	private inline function pixelSize(logical:Float):Int
	{
		return Std.int(Math.ceil(logical * options.scale));
	}

	public function canFit(width:Int, height:Int):Bool
	{
		ensureActive();
		return width > 0 && height > 0 && pagePacker != null && pagePacker.canFit(width, height, options.padding);
	}

	public function clear():Void
	{
		ensureActive();
		disposePageResources(true);
		createReplacementPage();
		@:privateAccess __clearRegions();
		sources = new IntMap();
	}

	public function compact():Bool
	{
		ensureActive();
		var snapshots = captureRegionSnapshots();
		if (snapshots.length == 0)
		{
			clear();
			return false;
		}

		var previousTexture = texture;
		var previousBitmapData = pageBitmapData;
		var changed = false;
		createReplacementPage();
		@:privateAccess __clearRegions();

		// Names that share pixels have the same rectangle, and sort next to each other
		var movedFrom:Rectangle = null;
		var compactedRegion:Rectangle = null;
		for (snapshot in snapshots)
		{
			if (movedFrom == null || !rectEquals(movedFrom, snapshot.region))
			{
				movedFrom = snapshot.region;
				var sourceTexture = createPageTextureView(previousTexture, snapshot.region);
				var placement = reserve(pixelSize(snapshot.region.width), pixelSize(snapshot.region.height));
				writeTexture(sourceTexture, placement);
				sourceTexture.dispose();
				compactedRegion = logicalRegionFor(placement);
				moveShared(movedFrom, compactedRegion);
			}
			if (!changed && !rectEquals(snapshot.region, compactedRegion))
			{
				changed = true;
			}
			addRegion(snapshot.name, compactedRegion.clone(), snapshot.frame, snapshot.rotated, snapshot.flipX, snapshot.flipY);
		}
		for (peers in sources) for (peer in peers) peer.settle();

		disposeSnapshotResources(previousTexture, previousBitmapData);
		return changed;
	}

	public function evict(name:String, shouldCompact:Bool = false):Bool
	{
		ensureActive();
		var region = name != null ? getRegion(name) : null;
		if (region == null) return false;
		removeRegion(name);
		// The space is free once the last name for its pixels goes
		if (!isPlaced(region))
		{
			if (pagePacker == null || !pagePacker.release(region, options.padding))
			{
				throw new StateError("DynamicTextureAtlas failed to release packed space for `" + name + "`.");
			}
			forgetShared(region);
		}
		if (getNames().length == 0)
		{
			clear();
			return true;
		}
		if (shouldCompact)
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
				pageBitmapData=BitmapData.fromBytes(options.pageWidth,options.pageHeight,bytes,true,options.premultipliedAlpha);
				var cpuTexture=Texture.fromPixels(options.pageWidth,options.pageHeight,bytes,new TextureOptions(options.scale,false,options.premultipliedAlpha));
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
		if (pageBitmapData != null)
		{
			pageBitmapData.dispose();
			pageBitmapData = null;
		}
		pagePacker = null;
	}

	private function disposeSnapshotResources(snapshotTexture:Texture, snapshotBitmapData:BitmapData):Void
	{
		if (snapshotTexture != null)
		{
			snapshotTexture.dispose();
		}
		if (snapshotBitmapData != null)
		{
			snapshotBitmapData.dispose();
		}
	}

	private function logicalRegionFor(pixelRegion:Rectangle):Rectangle
	{
		return new Rectangle(pixelRegion.x / options.scale, pixelRegion.y / options.scale, pixelRegion.width / options.scale, pixelRegion.height / options.scale);
	}

	private function isPlaced(region:Rectangle):Bool
	{
		for (placed in regions) if (rectEquals(placed, region)) return true;
		return false;
	}

	/** An entry about to get pixels of its own can't share them, and is no longer a copy of what it was added from. */
	private function detachSource(name:String, region:Rectangle):Void
	{
		for (other in regions.keys())
		{
			if (other != name && rectEquals(regions.get(other), region))
				throw new ArgumentError("DynamicTextureAtlas can't change `" + name + "` alone: `" + other + "` shares its pixels.");
		}
		forgetShared(region);
	}

	private function forgetShared(region:Rectangle):Void
	{
		for (serial in sources.keys())
		{
			var peers = sources.get(serial);
			for (peer in peers) if (rectEquals(peer.placement, region))
			{
				peers.remove(peer);
				if (peers.length == 0) sources.remove(serial);
				return;
			}
		}
	}

	private function moveShared(from:Rectangle, to:Rectangle):Void
	{
		for (peers in sources) for (peer in peers) if (peer.movedTo == null && rectEquals(peer.placement, from))
		{
			peer.movedTo = to;
			return;
		}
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
				AtlasBitmapTools.blitBitmapData(pageBitmapData, bitmapData, Std.int(placement.x), Std.int(placement.y), options.padding);
				uploadPlacement(placement);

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
					AtlasBitmapTools.blitBitmapData(pageBitmapData, bitmapData, Std.int(placement.x), Std.int(placement.y), options.padding);
					uploadPlacement(placement);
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

	private function pagePixels(rect:Rectangle):haxe.io.Bytes {
		if(!pageBitmapData.premultipliedAlpha)return pageBitmapData.getPixels(rect);
		var width=Std.int(rect.width),height=Std.int(rect.height),result=haxe.io.Bytes.alloc(width*height*4);
		var bytes=pageBitmapData.image.buffer.data.toBytes();
		for(row in 0...height)result.blit(row*width*4,bytes,((Std.int(rect.y)+row)*options.pageWidth+Std.int(rect.x))*4,width*4);
		return result;
	}
	/** Sends the part of the page `placement` and its padding take, which is all that changed: the rest is already there. */
	private function uploadPlacement(placement:Rectangle):Void
	{
		var padding = options.padding;
		var rect = new Rectangle(placement.x - padding, placement.y - padding, placement.width + padding * 2, placement.height + padding * 2);
		texture.data.__updatePixelRegion(Std.int(rect.x), Std.int(rect.y), Std.int(rect.width), Std.int(rect.height), pagePixels(rect));
	}
}

/** The pixels of one packed source: the part of a texture's data they were copied from, and where they are on the page. */
private class DynamicTextureAtlasSource
{
	public var placement:Rectangle;
	/** Where a compaction in progress has put them. */
	public var movedTo:Rectangle;

	private var region:Rectangle;
	private var revision:Int;

	public function new(texture:Texture, placement:Rectangle)
	{
		region = texture.region.clone();
		revision = texture.data.contentRevision;
		this.placement = placement;
	}

	/** Whether these are the pixels of `texture`, whose data these were filed under. */
	public function matches(texture:Texture):Bool
	{
		return texture.data.contentRevision == revision && texture.region.x == region.x && texture.region.y == region.y
			&& texture.region.width == region.width && texture.region.height == region.height;
	}

	public function settle():Void
	{
		if (movedTo != null) placement = movedTo;
		movedTo = null;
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
