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
		if (getRotation(name) || getFrame(name) != null
			|| bitmapData.width != Math.round(region.width * options.scale)
			|| bitmapData.height != Math.round(region.height * options.scale))
			throw new ArgumentError("In-place replacement requires an untrimmed, unrotated entry of identical native dimensions.");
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
		var placementWidth = Std.int(Math.ceil(texture.width * options.scale));
		var placementHeight = Std.int(Math.ceil(texture.height * options.scale));
		var placement = reserve(placementWidth, placementHeight);
		writeTexture(texture, placement);
		addRegion(name, logicalRegionFor(placement), texture.frame, texture.rotated);
		return getTexture(name);
	}

	public override function getTexture(name:String):Texture
	{
		if (texture == null) return null;
		var region = getRegion(name);
		return createPageTextureView(texture, region, getFrame(name), getRotation(name));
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

		for (snapshot in snapshots)
		{
			var sourceTexture = createPageTextureView(previousTexture, snapshot.region, snapshot.frame, snapshot.rotated);
			var placementWidth = Std.int(Math.ceil(sourceTexture.width * options.scale));
			var placementHeight = Std.int(Math.ceil(sourceTexture.height * options.scale));
			var placement = reserve(placementWidth, placementHeight);
			writeTexture(sourceTexture, placement);
			sourceTexture.dispose();

			var compactedRegion = logicalRegionFor(placement);
			if (!changed && !rectEquals(snapshot.region, compactedRegion))
			{
				changed = true;
			}
			addRegion(snapshot.name, compactedRegion, snapshot.frame, snapshot.rotated);
		}

		disposeSnapshotResources(previousTexture, previousBitmapData);
		return changed;
	}

	public function evict(name:String, shouldCompact:Bool = false):Bool
	{
		ensureActive();
		var region = name != null ? getRegion(name) : null;
		if (region == null) return false;
		if (pagePacker == null || !pagePacker.release(region, options.padding))
		{
			throw new StateError("DynamicTextureAtlas failed to release packed space for `" + name + "`.");
		}
		removeRegion(name);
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

	private function createPageTextureView(pageTexture:Texture, region:Rectangle, ?frame:Rectangle, rotated:Bool = false):Texture
	{
		if (pageTexture == null || region == null) return null;
		return switch (buildMode)
		{
			case CPU:
				Texture.fromTexture(pageTexture, region, frame, rotated);

			case GPU:
				Texture.fromTopLeftPageRegion(pageTexture, region, frame, rotated);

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
			snapshots.push(new DynamicTextureAtlasRegionSnapshot(name, region, getFrame(name), getRotation(name)));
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
				uploadPage();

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
				var bitmapData = sourceTexture.toBitmapData(true);
				var bitmapError:Dynamic = null;
				try
				{
					AtlasBitmapTools.blitBitmapData(pageBitmapData, bitmapData, Std.int(placement.x), Std.int(placement.y), options.padding);
					uploadPage();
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
	private function uploadPage():Void
	{
		@:privateAccess texture.data.__replacePixels(pageBitmapData.width, pageBitmapData.height,
			pageBitmapData.premultipliedAlpha ? pageBitmapData.image.buffer.data.toBytes() : pageBitmapData.getPixels(pageBitmapData.rect),
			pageBitmapData.premultipliedAlpha);
	}
}

private class DynamicTextureAtlasRegionSnapshot
{
	public var frame:Rectangle;
	public var name:String;
	public var region:Rectangle;
	public var rotated:Bool;

	public function new(name:String, region:Rectangle, frame:Rectangle, rotated:Bool)
	{
		this.name = name;
		this.region = region != null ? region.clone() : null;
		this.frame = frame != null ? frame.clone() : null;
		this.rotated = rotated;
	}
}
