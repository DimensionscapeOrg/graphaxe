package gx.textures;

import haxe.ds.ObjectMap;
import haxe.io.Bytes;
import gx.rendering.RenderTarget;
import gx.rendering.RenderContext;
import gx.rendering.TextureHandle;
import gx.math.Rectangle;
import gx.textures._internal.PixelUpdateJournal;

/**
 * Shared native texture payload used by one or more {@link Texture} wrappers.
 *
 * Most users work with {@link Texture} instead of constructing `TextureData` directly. This type is
 * mainly useful when you need explicit control over shared pixel payloads or render-target state.
 */
class TextureData
{
	/** Assigned texture-array family, if any. */
	public var arrayFamily(default, null):TextureArrayFamily;
	/** Assigned texture-array layer inside the family, or `-1` when unassigned. */
	public var arrayFamilyLayer(default, null):Int = -1;
	/** Optional compressed texture payload for ASTC or BC7 textures. */
	public var compressed(default, null):CompressedTextureData;
	/** Whether the payload has been disposed. */
	public var disposed(default, null):Bool = false;
	/** Source-backed GPU-only storage. Its owner must reload it after context loss. */
	@:allow(gx._internal.lime.rendering.GLRenderContext)
	@:allow(gx.textures.TextureReplica)
	public var uploadOnly(default, null):Bool = false;
	/** Source-backed format/size metadata, without pretending CPU compressed levels are retained. */
	@:allow(gx._internal.lime.rendering.GLRenderContext)
	@:allow(gx.textures.TextureReplica)
	public var uploadSpec(default, null):gx.rendering.TextureUploadSpec;
	/** Optional bounded reload recipe. The original producer owns/revokes its lifetime. */
	@:allow(gx.textures.TextureUploadQueue)
	@:allow(gx.textures.TextureReplica)
	public var rowSource(default,null):ITextureRowSource;
	/** Optional immutable borrowed payload identity, not ownership. Lets a render adapter reuse a
	 * resident original only while the snapshot still matches; reload eligibility remains separate.
	 */
	@:allow(gx.textures.TextureReplica)
	public var borrowedPayload(default,null):TexturePayloadSnapshot;
	/** Permission for higher-level residency management. GX itself applies no policy. */
	public var automaticBatching(default, set):Bool = true;
	private function set_automaticBatching(value:Bool):Bool {
		if(automaticBatching != value) { automaticBatching=value; if(placement!=null)placement.sourceChanged(); }
		return value;
	}
	/** Producer consent to borrow another backing without changing existing array membership.
	 * Authored families default to exclusive ownership. This is permission, not packing policy.
	 */
	public var allowFamilyPlacement(default, set):Bool = false;
	private function set_allowFamilyPlacement(value:Bool):Bool {
		if (allowFamilyPlacement != value) { allowFamilyPlacement=value; if(placement!=null)placement.sourceChanged(); }
		return value;
	}
	/** Optional borrowed packed placement. Existing CPU UVs always remain source-relative. */
	public var placement(default, null):TexturePlacement;
	/** Monotonic pixel revision; publishers use it to avoid stale packed copies. */
	public var contentRevision(get, never):Int;
	private static var __nextSerial:Int = 0;
	/** Tells one payload from another without holding on to it. */
	@:allow(gx.textures.DynamicTextureAtlas)
	private final __serial:Int = __nextSerial++;
	private inline function get_contentRevision():Int return __revision;
	/** Publish only outside rendering; caller owns placement/page lifetime and scene invalidation. */
	public function setPlacement(value:TexturePlacement):Void {
		if (value != null && (value.source != this || !value.valid))
			throw new gx.errors.ArgumentError("Invalid texture placement publication.");
		placement=value;
	}
	/**
	 * Hint used by the batcher when deciding whether automatic multi-texture promotion should span
	 * this payload boundary. Higher values make the renderer more likely to keep this texture in its
	 * own batching band instead of opportunistically mixing it with lower-priority outsiders.
	 */
	public var multiBatchPriority(default, set):Int = 0;
	/** Native texture width in pixels. */
	public var width:Int;
	/** Native texture height in pixels. */
	public var height:Int;
	/** CPU pixel bytes for uncompressed textures, when retained. */
	public var pixels:Null<Bytes>;
	/** Texture creation options associated with the payload. */
	public var options(default, null):TextureOptions;
	/** Whether the payload uses premultiplied alpha. */
	public var premultipliedAlpha:Bool;
	/** Render target when the payload is backed by offscreen rendering. */
	public var renderTarget(default, null):RenderTarget;
	/**
	 * Whether a render target holds its content top row first, as an image does. Render targets are otherwise stored
	 * bottom row first, as GL renders them. Filter captures and passes are drawn upside down into their targets so they
	 * are stored this way, which gives filter shaders a top-left texture origin. Set by whatever draws the content.
	 */
	public var topRowFirst:Bool = false;
	@:allow(gx.display.BitmapData)
	@:allow(gx._internal.lime.rendering.GLRenderContext)
	@:allow(gx._internal.lime.rendering.VulkanRenderContext)
	@:allow(gx.textures.TextureArrayFamily)
	private var __context:RenderContext;
	@:allow(gx._internal.lime.rendering.GLRenderContext)
	@:allow(gx._internal.lime.rendering.VulkanRenderContext)
	@:allow(gx.textures.TextureArrayFamily)
	private var __contexts:ObjectMap<RenderContext, Bool>;
	@:allow(gx._internal.lime.rendering.GLRenderContext)
	@:allow(gx._internal.lime.rendering.VulkanRenderContext)
	@:allow(gx.text._internal.renderer.graphaxe.GraphaxeTextRenderer)
	private var __revision:Int = 0;
	private var __pixelUpdates:PixelUpdateJournal;
	private var __blankRevision:Int = -1;
	@:allow(gx._internal.lime.rendering.GLRenderContext)
	@:allow(gx._internal.lime.rendering.VulkanRenderContext)
	private var __textureHandle:TextureHandle;

	/**
	 * Creates native texture payload metadata.
	 *
	 * @param width Native texture width in pixels.
	 * @param height Native texture height in pixels.
	 * @param pixels Optional uncompressed RGBA pixel bytes.
	 * @param premultipliedAlpha Whether the payload uses premultiplied alpha.
	 * @param renderTarget Optional render target that owns the payload.
	 * @param options Texture creation options.
	 * @param compressed Optional compressed payload for ASTC or BC7 textures.
	 */
	public function new(width:Int, height:Int, ?pixels:Bytes, premultipliedAlpha:Bool = true, ?renderTarget:RenderTarget, ?options:TextureOptions,
			?compressed:CompressedTextureData)
	{
		this.width = width;
		this.height = height;
		this.pixels = pixels;
		this.compressed = compressed;
		this.premultipliedAlpha = premultipliedAlpha;
		this.renderTarget = renderTarget;
		this.options = options != null ? options.clone() : new TextureOptions(1.0, false, premultipliedAlpha);
		this.options.premultipliedAlpha = premultipliedAlpha;
		if (this.compressed != null)
		{
			this.options.mipMapping = this.compressed.levels != null && this.compressed.levels.length > 1;
		}
	}

	/** @return `true` when this payload represents a render target instead of a sampled image. */
	public inline function isRenderTarget():Bool
	{
		return renderTarget != null;
	}

	/** @return `true` when the content is stored bottom row first, so `v` runs up the image: a render target not drawn `topRowFirst`. */
	public inline function isStoredBottomUp():Bool
	{
		return renderTarget != null && !topRowFirst;
	}

	/**
	 * Returns whether the payload uses mip maps.
	 *
	 * Compressed textures report mip usage from their level list, while regular textures also require
	 * power-of-two native dimensions.
	 */
	public inline function usesMipMapping():Bool
	{
		if (compressed != null) return compressed.levels != null && compressed.levels.length > 1;
		return options != null && options.mipMapping && isPowerOfTwo(width) && isPowerOfTwo(height);
	}

	/** @return `true` for compressed CPU payloads or source-backed compressed GPU storage. */
	public inline function isCompressed():Bool
	{
		return compressed != null || (uploadSpec != null && uploadSpec.isCompressed);
	}

	private static inline function isPowerOfTwo(value:Int):Bool
	{
		return value > 0 && (value & (value - 1)) == 0;
	}

	private inline function set_multiBatchPriority(value:Int):Int
	{
		var next=value > 0 ? value : 0;
		if(next!=multiBatchPriority) { multiBatchPriority=next; if(placement!=null)placement.sourceChanged(); }
		return multiBatchPriority;
	}

	@:allow(gx.textures.RenderTexture)
	@:dox(hide)
	private function __setRenderTarget(value:RenderTarget):Void
	{
		renderTarget = value;
	}

	@:allow(gx.textures.Texture)
	@:allow(gx.textures.TextureArrayFamily)
	@:dox(hide)
	private function __dispose():Void
	{
		if (disposed) return;

		if(placement!=null)placement.sourceChanged();
		disposed = true;
		var ownerContexts = __snapshotContexts();
		for (ownerContext in ownerContexts)
		{
			if (ownerContext != null)
			{
				ownerContext.releaseTextureData(this);
			}
		}
		if (arrayFamily != null)
		{
			arrayFamily.removeTextureData(this);
		}

		pixels = null;
		compressed = null;
		uploadSpec = null;
		rowSource = null;
		borrowedPayload = null;
		renderTarget = null;
		arrayFamilyLayer = -1;
		__textureHandle = null;
		__context = null;
		__contexts = null;
	}

	@:allow(gx._internal.lime.rendering.GLRenderContext)
	@:allow(gx._internal.lime.rendering.VulkanRenderContext)
	@:dox(hide)
	private function __registerContext(context:RenderContext, ?handle:TextureHandle):Void
	{
		if (context != null)
		{
			if (__contexts == null) __contexts = new ObjectMap();
			__contexts.set(context, true);
			__context = context;
		}
		if (handle != null)
		{
			__textureHandle = handle;
		}
	}

	@:allow(gx._internal.lime.rendering.GLRenderContext)
	@:allow(gx._internal.lime.rendering.VulkanRenderContext)
	@:dox(hide)
	private function __unregisterContext(context:RenderContext, ?handle:TextureHandle):Void
	{
		if (__contexts != null && context != null)
		{
			__contexts.remove(context);
		}
		if (__context == context)
		{
			__context = null;
			if (__contexts != null)
			{
				for (remaining in __contexts.keys())
				{
					if (remaining != null)
					{
						__context = remaining;
						break;
					}
				}
			}
		}
		if (handle != null && __textureHandle == handle)
		{
			__textureHandle = null;
		}
	}

	@:allow(gx.textures.TextureArrayFamily)
	@:dox(hide)
	private function __snapshotContexts():Array<RenderContext>
	{
		var contexts:Array<RenderContext> = [];
		if (__contexts != null)
		{
			for (context in __contexts.keys())
			{
				if (context != null) contexts.push(context);
			}
		}
		if (__context != null)
		{
			var hasContext = false;
			for (context in contexts)
			{
				if (context == __context)
				{
					hasContext = true;
					break;
				}
			}
			if (!hasContext) contexts.push(__context);
		}
		return contexts;
	}

	private function __invalidateArrayFamilyContexts():Void
	{
		if (arrayFamily == null) return;
		var contexts = __snapshotContexts();
		for (context in contexts)
		{
			if (context != null)
			{
				context.invalidateTextureArrayFamily(arrayFamily);
			}
		}
	}

	@:allow(gx.textures.TextureArrayFamily)
	@:dox(hide)
	private function __setArrayFamily(family:TextureArrayFamily, layer:Int):Void
	{
		if(placement!=null)placement.sourceChanged();
		arrayFamily = family;
		arrayFamilyLayer = layer;
	}
	/** Revoking a source lease must also invalidate commands retained by a placement owner. */
	@:allow(gx.textures.TextureUploadTicket)
	private function __sourceRevoked():Void {if(placement!=null)placement.sourceChanged();}

	@:allow(gx.text._internal.renderer.graphaxe.GraphaxeTextRenderer)
	@:allow(gx.textures.TextureStream)
	@:allow(gx.textures.TextureReplica)
	@:allow(gx._internal.lime.rendering.VulkanRenderContext)
	@:dox(hide)
	private function __replacePixels(width:Int, height:Int, pixels:Bytes, premultipliedAlpha:Bool):Void
	{
		if (disposed) return;

		this.width = width;
		this.height = height;
		this.pixels = pixels;
		this.compressed = null;
		this.uploadSpec = null;
		this.rowSource = null;
		this.uploadOnly = false;
		this.renderTarget = null;
		this.premultipliedAlpha = premultipliedAlpha;
		if (this.options == null)
		{
			this.options = new TextureOptions(1.0, false, premultipliedAlpha);
		}
		this.options.premultipliedAlpha = premultipliedAlpha;
		__revision++;
		if(placement!=null)placement.sourceChanged();
		if (__pixelUpdates != null) __pixelUpdates.reset(__revision);
		__invalidateArrayFamilyContexts();
	}

	/**
	 * Tells the renderers that `pixels` changed in place, so the texture is sent to the GPU again before it is next drawn.
	 *
	 * `Texture.fromPixels` keeps the `Bytes` it is given rather than copying them. Code that owns those bytes and
	 * redraws into them, a software renderer, a video decoder or an emulator writing each frame, calls this after
	 * writing. With `region`, only that rectangle is uploaded; without it, the whole texture is.
	 *
	 * @param region Changed area in pixels, or `null` for the whole texture.
	 * @throws StateError If the texture has no CPU pixels to upload (compressed, a render target, GPU-only or disposed).
	 * @throws ArgumentError If `region` is empty or reaches outside the texture.
	 */
	public function markPixelsChanged(?region:Rectangle):Void
	{
		requireCpuPixels("markPixelsChanged");
		__markContentUpdated(region);
	}

	/**
	 * Copies `bytes` into the rectangle at (`x`, `y`) of `pixels`; only that rectangle is uploaded before the texture
	 * is next drawn.
	 *
	 * @param bytes RGBA pixels for the rectangle, row by row: `width * height * 4` bytes, in this texture's alpha mode.
	 * @throws StateError If the texture has no CPU pixels to write (compressed, a render target, GPU-only or disposed).
	 * @throws ArgumentError If the rectangle is empty or reaches outside the texture, or `bytes` is the wrong length.
	 */
	public function writePixels(x:Int, y:Int, width:Int, height:Int, bytes:Bytes):Void
	{
		requireCpuPixels("writePixels");
		__updatePixelRegion(x, y, width, height, bytes);
	}

	private function requireCpuPixels(method:String):Void
	{
		if (disposed || pixels == null || uploadOnly || isCompressed() || isRenderTarget())
			throw new gx.errors.StateError(method + " needs a texture with CPU RGBA pixels; this one is "
				+ (disposed ? "disposed" : isRenderTarget() ? "a render target" : isCompressed() ? "compressed" : "GPU-only") + ".");
	}

	@:allow(gx.textures.DynamicTextureAtlas)
	@:allow(gx.text._internal.renderer.graphaxe.GraphaxeTextRenderer)
	@:dox(hide)
	private function __updatePixelRegion(x:Int, y:Int, width:Int, height:Int, bytes:Bytes):Void {
		if (disposed || pixels == null || isCompressed() || isRenderTarget())
			throw new gx.errors.StateError("Regional updates require live CPU RGBA pixels.");
		if (x < 0 || y < 0 || width <= 0 || height <= 0 || x + width > this.width || y + height > this.height
			|| bytes == null || bytes.length != width * height * 4)
			throw new gx.errors.ArgumentError("Invalid texture pixel update rectangle or byte count.");
		for (row in 0...height) pixels.blit(((y + row) * this.width + x) * 4, bytes, row * width * 4, width * 4);
		__notePixels(x, y, width, height);
	}

	/** Replaces a region, and the `edge` pixels on each side of it with the region's outermost ones. */
	@:allow(gx.textures.DynamicTextureAtlas)
	private function __writeWithEdge(x:Int, y:Int, width:Int, height:Int, bytes:Bytes, edge:Int):Void {
		if (disposed || pixels == null || isCompressed() || isRenderTarget()) throw new gx.errors.StateError("Regional updates require live CPU RGBA pixels.");
		if (x < edge || y < edge || width <= 0 || height <= 0 || x + width + edge > this.width || y + height + edge > this.height
			|| bytes == null || bytes.length != width * height * 4) throw new gx.errors.ArgumentError("Invalid texture pixel update rectangle or byte count.");
		var stride = this.width * 4, length = width * 4;
		for (row in 0...height) {
			var at = (y + row) * stride + x * 4, from = row * length;
			pixels.blit(at, bytes, from, length);
			if (edge == 0) continue;
			var left = bytes.getInt32(from), right = bytes.getInt32(from + length - 4);
			for (i in 0...edge) {
				pixels.setInt32(at - (i + 1) * 4, left);
				pixels.setInt32(at + length + i * 4, right);
			}
		}
		var top = y * stride + (x - edge) * 4, bottom = top + (height - 1) * stride;
		for (i in 1...edge + 1) {
			pixels.blit(top - i * stride, pixels, top, length + edge * 8);
			pixels.blit(bottom + i * stride, pixels, bottom, length + edge * 8);
		}
		__notePixels(x - edge, y - edge, width + edge * 2, height + edge * 2);
	}

	private function __notePixels(x:Int, y:Int, width:Int, height:Int):Void {
		if (__pixelUpdates == null) { __pixelUpdates = new PixelUpdateJournal(); __pixelUpdates.reset(__revision); }
		__revision++;
		if (placement != null) placement.sourceChanged();
		__pixelUpdates.record(__revision, new Rectangle(x, y, width, height));
		__invalidateArrayFamilyContexts();
	}

	/** Copies a part of another texture's pixels, of the same alpha, to this one's. */
	@:allow(gx.textures._internal.TextureTreeTidier)
	private function __copyPixelRegion(source:TextureData, sourceX:Int, sourceY:Int, x:Int, y:Int, width:Int, height:Int):Void {
		if (disposed || pixels == null || source.pixels == null) throw new gx.errors.StateError("Pixels are copied between live CPU textures.");
		if (x < 0 || y < 0 || sourceX < 0 || sourceY < 0 || width <= 0 || height <= 0 || x + width > this.width || y + height > this.height
			|| sourceX + width > source.width || sourceY + height > source.height) throw new gx.errors.ArgumentError("Invalid texture pixel copy.");
		for (row in 0...height) pixels.blit(((y + row) * this.width + x) * 4, source.pixels, ((sourceY + row) * source.width + sourceX) * 4, width * 4);
		__notePixels(x, y, width, height);
	}

	@:allow(gx._internal.lime.rendering.GLRenderContext)
	@:allow(gx._internal.lime.rendering.VulkanRenderContext)
	@:allow(gx.textures.TextureReplica)
	@:allow(gx.textures._internal.TextureTreeTidier)
	private function __dirtyPixelsSince(revision:Int):Rectangle {
		return __pixelUpdates != null && __pixelUpdates.revision == __revision ? __pixelUpdates.since(revision) : null;
	}

	/** Says that its pixels are all clear, so that until they are replaced only what is written has to be sent, even at first. */
	@:allow(gx.textures.DynamicTextureAtlas)
	private function __startBlank():Void {
		if (__pixelUpdates == null) __pixelUpdates = new PixelUpdateJournal();
		__pixelUpdates.reset(__revision);
		__blankRevision = __revision;
	}

	/** All that was ever written, if it started blank, or null if that isn't known. */
	@:allow(gx._internal.lime.rendering.GLRenderContext)
	private function __writtenRegions():Array<Rectangle> {
		if (__blankRevision < 0) return null;
		return __revision == __blankRevision ? [] : __dirtyRegionsSince(__blankRevision);
	}

	/** The same in one rectangle or more, without what lies between changes far apart. Null where that is. */
	@:allow(gx._internal.lime.rendering.GLRenderContext)
	private function __dirtyRegionsSince(revision:Int):Array<Rectangle> {
		return __pixelUpdates != null && __pixelUpdates.revision == __revision ? __pixelUpdates.regionsSince(revision) : null;
	}

	@:allow(gx._internal.lime.rendering.GLRenderContext)
	@:allow(gx._internal.lime.rendering.VulkanRenderContext)
	@:allow(gx.textures.DynamicTextureAtlas)
	private function __pixelRegionBytes(rect:Rectangle):Bytes {
		var width = Std.int(rect.width), height = Std.int(rect.height), result = Bytes.alloc(width * height * 4);
		for (row in 0...height) result.blit(row * width * 4, pixels, ((Std.int(rect.y) + row) * this.width + Std.int(rect.x)) * 4, width * 4);
		return result;
	}

	@:allow(gx.runtime.GraphaxeRuntime)
	@:allow(gx.textures.TextureReplica)
	@:dox(hide)
	private function __markContentUpdated(?pixelRegion:Rectangle):Void
	{
		if (disposed) return;
		if(pixelRegion!=null) {
			if(pixels==null || isRenderTarget() || isCompressed() || pixelRegion.x<0 || pixelRegion.y<0
				|| pixelRegion.width<=0 || pixelRegion.height<=0 || pixelRegion.right>width || pixelRegion.bottom>height)
				throw new gx.errors.ArgumentError("Invalid borrowed pixel-region notification.");
			if(__pixelUpdates==null) { __pixelUpdates=new PixelUpdateJournal(); __pixelUpdates.reset(__revision); }
		}
		__revision++;
		if(placement!=null)placement.sourceChanged();
		if (__pixelUpdates != null) {
			if(pixelRegion!=null)__pixelUpdates.record(__revision,pixelRegion.clone()); else __pixelUpdates.reset(__revision);
		}
		__invalidateArrayFamilyContexts();
	}

}
