package gx.textures;

import haxe.io.Bytes;
import lime.app.Future;
import gx.display.BitmapData;
import gx.errors.ArgumentError;
import gx.errors.StateError;
import gx.math.Rectangle;
import gx.rendering.VertexData;
import gx.textures.TextureArrayFamily;

/**
 * GPU texture wrapper used by images, atlases, tilemaps, and text rendering.
 *
 * A texture normally owns its underlying {@link TextureData}, but subtextures and wrappers created
 * from existing data share the same native allocation instead.
 */
class Texture
{
	private static var sharedWhitePixelTexture:Texture;

	/** Shared native texture payload. */
	public var data(default, null):TextureData;
	/** Optional trimmed frame rectangle in texture-space units. */
	public var frame(default, null):Rectangle;
	/** Native texture height in pixels. */
	public var nativeHeight(get, never):Int;
	/** Native texture width in pixels. */
	public var nativeWidth(get, never):Int;
	/** Visible region inside the underlying texture, in logical texture units. */
	public var region(default, null):Rectangle;
	/** Whether UVs should be interpreted as a rotated atlas region. */
	public var rotated(default, null):Bool;
	/** Whether the region is drawn mirrored left to right. The texture's size and frame are those of the picture as drawn. */
	public var flipX(default, null):Bool;
	/** Whether the region is drawn mirrored top to bottom. */
	public var flipY(default, null):Bool;
	/**
	 * Another number each time the texture is moved to other storage (`gx.textures.RegionCache` and
	 * `gx.textures.TextureTree.tidy` move the textures they manage), and `0` until then: geometry built from its old UVs is
	 * stale. Meshes compare it as they are drawn. No two moves have the same number, whichever textures they were of.
	 *
	 * A texture cut from one that is moved goes with it. It does so when this or a UV is read, so read one of them before
	 * its `data` or `region`.
	 */
	public var placementRevision(get, never):Int;
	/** Content scale factor applied when converting native pixels to logical units. */
	public var scale(get, never):Float;
	/**
	 * Hint used by automatic multi-texture batching. Higher values make the renderer more likely to
	 * split before mixing this texture with lower-priority outsiders.
	 */
	public var multiBatchPriority(get, set):Int;
	/** Logical width of the texture, including frame trimming when present. */
	public var width(get, never):Float;
	/** Logical height of the texture, including frame trimming when present. */
	public var height(get, never):Float;

	/** Frame x offset, or `0` when the texture is not trimmed. */
	public var frameX(get, never):Float;
	/** Frame y offset, or `0` when the texture is not trimmed. */
	public var frameY(get, never):Float;
	/** Untrimmed frame width when available, otherwise the region width. */
	public var frameWidth(get, never):Float;
	/** Untrimmed frame height when available, otherwise the region height. */
	public var frameHeight(get, never):Float;
	/** Visible trimmed width in display space, accounting for atlas rotation. */
	public var trimmedWidth(get, never):Float;
	/** Visible trimmed height in display space, accounting for atlas rotation. */
	public var trimmedHeight(get, never):Float;
	/** Left U coordinate for the visible region. */
	public var u1(get, never):Float;
	/** Top V coordinate for the visible region. */
	public var v1(get, never):Float;
	/** Right U coordinate for the visible region. */
	public var u2(get, never):Float;
	/** Bottom V coordinate for the visible region. */
	public var v2(get, never):Float;

	/** The number of the last move of any texture: while it is the same, nothing that was up to date is out of date. */
	@:allow(gx)
	private static var __moves(default, null):Int = 0;

	private var disposed:Bool = false;
	/** Whether its owner may move it, or that of what it was cut from. */
	@:allow(gx)
	private var __movable:Bool = false;
	private var ownsData:Bool;
	private var placements:Int = 0;
	/** What it was cut from, if that may be moved, and where that was when this was last put beside it. */
	private var origin:Texture;
	private var originPlacement:Int = 0;
	private var originRotated:Bool = false;
	private var originX:Float = 0.0;
	private var originY:Float = 0.0;

	/**
	 * Creates a texture wrapper around native texture data.
	 *
	 * @param data Backing texture payload.
	 * @param region Optional visible region within the native texture.
	 * @param frame Optional untrimmed frame rectangle for atlas-trimmed textures.
	 * @param ownsData Whether disposing this texture should dispose the shared texture data.
	 * @param rotated Whether the region is stored rotated in atlas space.
	 * @param flipX Whether the region is drawn mirrored left to right.
	 * @param flipY Whether the region is drawn mirrored top to bottom.
	 */
	public function new(data:TextureData, ?region:Rectangle, ?frame:Rectangle, ownsData:Bool = true, rotated:Bool = false, flipX:Bool = false,
			flipY:Bool = false)
	{
		this.data = data;
		this.ownsData = ownsData;
		this.rotated = rotated;
		this.flipX = flipX;
		this.flipY = flipY;
		var resolvedScale = resolveScale(data);
		this.region = region != null ? region : new Rectangle(0, 0, data.width / resolvedScale, data.height / resolvedScale);
		this.frame = frame != null ? frame.clone() : null;
	}

	/**
	 * Creates a texture from a supported source object.
	 *
	 * Supported inputs are {@link Texture}, {@link TextureData}, {@link BitmapData}, and file-path
	 * strings.
	 *
	 * @param data Source object to wrap or upload.
	 * @param options Optional texture options used for bitmap or file-backed sources.
	 * @return Resolved texture, or `null` when `data` is `null`.
	 * @throws ArgumentError If the source type is unsupported.
	 */
	public static function fromData(data:Dynamic, ?options:TextureOptions):Texture
	{
		if (data == null) return null;
		if (Std.isOfType(data, Texture)) return cast data;
		if (Std.isOfType(data, TextureData)) return new Texture(cast data, null, null, false);
		var sourceOptions:Dynamic;
		if (options != null) sourceOptions = options;
		else sourceOptions = false;
		if (Std.isOfType(data, BitmapData)) return fromBitmapData(cast data, sourceOptions);
		if (Std.isOfType(data, String)) return fromFile(cast data, sourceOptions);
		throw new ArgumentError("Unsupported texture data source: " + Type.typeof(data));
	}

	/**
	 * Creates a texture from raw RGBA pixel bytes.
	 *
	 * @param width Native width in pixels.
	 * @param height Native height in pixels.
	 * @param pixels Pixel bytes in RGBA order.
	 * @param premultipliedAlphaOrOptions Premultiplied-alpha flag or a full options object.
	 * @param options Optional fallback options when the fourth parameter is a Boolean.
	 * @return Uploaded texture.
	 */
	public static function fromPixels(width:Int, height:Int, pixels:Bytes, premultipliedAlphaOrOptions:Dynamic = true, ?options:TextureOptions):Texture
	{
		var resolvedOptions = resolveOptions(premultipliedAlphaOrOptions, options);
		return new Texture(new TextureData(width, height, pixels, resolvedOptions.premultipliedAlpha, null, resolvedOptions));
	}

	/**
	 * Creates a texture from CPU-backed bitmap data.
	 *
	 * @param bitmapData Source bitmap.
	 * @param mipMappingOrOptions Mip-mapping flag or complete texture options.
	 * @param optimizeForRenderToTexture Whether the texture should favor render-target style usage.
	 * @param scale Logical content scale factor.
	 * @return Uploaded texture.
	 * @throws ArgumentError If `bitmapData` is null.
	 */
	public static function fromBitmapData(bitmapData:BitmapData, mipMappingOrOptions:Dynamic = false, optimizeForRenderToTexture:Bool = false, scale:Float = 1.0):Texture
	{
		if (bitmapData == null)
		{
			throw new ArgumentError("BitmapData must not be null.");
		}

		var resolvedOptions:TextureOptions = null;
		if (mipMappingOrOptions != null && Std.isOfType(mipMappingOrOptions, TextureOptions))
		{
			resolvedOptions = cast mipMappingOrOptions;
			resolvedOptions = resolvedOptions.clone();
		}
		else
		{
			resolvedOptions = new TextureOptions(scale > 0.0 ? scale : 1.0, mipMappingOrOptions == true, bitmapData.premultipliedAlpha, false, false,
				optimizeForRenderToTexture);
		}

		// Straight alpha, always -- `getPixels` un-premultiplies on the way
		// out whenever the buffer is premultiplied, so the bytes handed
		// over here have already been divided back out. Reporting the
		// bitmap's own flag instead described the buffer rather than the
		// bytes, and the two disagree for exactly the bitmaps that are
		// premultiplied: their translucent pixels reached the texture
		// labelled as pre-multiplied while holding straight values, so
		// nothing composited and every partial alpha came out opaque.
		resolvedOptions.premultipliedAlpha = false;
		#if (js && html5)
		// Its canvas stays off the graphics card, which would have to finish all it had been given before it gave the pixels back
		if (bitmapData.image != null) bitmapData.image.willReadFrequently = true;
		#end
		return fromPixels(bitmapData.width, bitmapData.height, bitmapData.getPixels(bitmapData.rect), resolvedOptions);
	}

	/**
	 * Creates a texture from an image file loaded synchronously into {@link BitmapData}.
	 *
	 * @param path Image file path.
	 * @param mipMappingOrOptions Mip-mapping flag or complete texture options.
	 * @param optimizeForRenderToTexture Whether the texture should favor render-target style usage.
	 * @param scale Logical content scale factor.
	 * @return Uploaded texture.
	 */
	public static function fromFile(path:String, mipMappingOrOptions:Dynamic = false, optimizeForRenderToTexture:Bool = false, scale:Float = 1.0):Texture
	{
		return fromBitmapData(BitmapData.fromFile(path), mipMappingOrOptions, optimizeForRenderToTexture, scale);
	}

	/**
	 * Creates a texture from a compressed ASTC or BC7 payload.
	 *
	 * @param bytes Encoded compressed texture bytes.
	 * @param sourcePath Optional source path used to infer the compression family.
	 * @param options Optional texture options applied to the decoded payload metadata.
	 * @return Texture backed by compressed texture data.
	 * @throws gx.errors.AssetError If the payload is invalid or unsupported.
	 */
	public static function fromCompressedBytes(bytes:Bytes, ?sourcePath:String, ?options:TextureOptions):Texture
	{
		return fromCompressedData(CompressedTextureParser.parse(bytes, sourcePath), options);
	}

	/** Creates a texture from an already parsed compressed payload (`CompressedTextureParser`). */
	public static function fromCompressedData(payload:CompressedTextureData, ?options:TextureOptions):Texture
	{
		var resolvedOptions = options != null ? options.clone() : new TextureOptions();
		resolvedOptions.mipMapping = payload.levels != null && payload.levels.length > 1;
		resolvedOptions.premultipliedAlpha = false;
		return new Texture(new TextureData(payload.width, payload.height, null, false, null, resolvedOptions, payload));
	}

	/** Creates a texture from a supported KTX2 payload. Prefer Ktx2Reader for indexed source reads. */
	public static function fromKtx2Bytes(bytes:Bytes, ?options:TextureOptions):Texture
	{
		var source = new gx.assets.BytesAssetSource(bytes);
		try
		{
			var texture = fromKtx2Reader(new Ktx2Reader(source), 0, true, options);
			source.close();
			return texture;
		}
		catch (error:Dynamic) { source.close(); throw error; }
	}

	/**
	 * Materializes a selected KTX2 resolution, optionally retaining its smaller compressed mips.
	 * Borrows the reader/source. Selected pixels/blocks are retained for normal upload and recovery;
	 * this is not a bounded GPU upload session. Raw authored mips are selected individually.
	 */
	public static function fromKtx2Reader(reader:Ktx2Reader, level:Int = 0, compressedMipmaps:Bool = true, ?options:TextureOptions):Texture
	{
		var info = reader.level(level);
		var resolved = options != null ? options.clone() : new TextureOptions();
		resolved.premultipliedAlpha = reader.premultipliedAlpha;
		resolved.mipMapping = false;
		if (reader.family == gx.assets.PackedTextureVariantFamily.RAW)
			return fromPixels(info.width, info.height, reader.readLevel(level), resolved);
		var payload:Array<CompressedTextureData.CompressedTextureLevel> = [];
		var end = compressedMipmaps ? reader.levelCount : level + 1;
		for (i in level...end)
		{
			var mip = reader.level(i);
			payload.push(new CompressedTextureData.CompressedTextureLevel(mip.width, mip.height, reader.readLevel(i)));
		}
		return new Texture(new TextureData(info.width, info.height, null, reader.premultipliedAlpha, null, resolved,
			new CompressedTextureData(reader.family, reader.internalFormat, info.width, info.height, payload)));
	}

	/**
	 * Loads an image file asynchronously and uploads it as a texture.
	 *
	 * @param path Image file path.
	 * @param mipMappingOrOptions Mip-mapping flag or complete texture options.
	 * @param optimizeForRenderToTexture Whether the texture should favor render-target style usage.
	 * @param scale Logical content scale factor.
	 * @return Future that resolves to the created texture or `null`.
	 */
	public static function loadFromFile(path:String, mipMappingOrOptions:Dynamic = false, optimizeForRenderToTexture:Bool = false, scale:Float = 1.0):Future<Texture>
	{
		return BitmapData.loadFromFile(path).then(function(bitmapData)
		{
			try
			{
				return Future.withValue(bitmapData != null ? fromBitmapData(bitmapData, mipMappingOrOptions, optimizeForRenderToTexture, scale) : null);
			}
			catch (error:Dynamic)
			{
				return cast Future.withError(error);
			}
		});
	}

	/**
	 * Creates a solid-color texture.
	 *
	 * @param width Texture width in pixels.
	 * @param height Texture height in pixels.
	 * @param color RGB color in `0xRRGGBB` form.
	 * @param alpha Alpha multiplier from `0.0` to `1.0`.
	 * @param options Optional texture options.
	 * @return Uploaded solid-color texture.
	 */
	public static function fromColor(width:Int, height:Int, color:Int, alpha:Float = 1.0, ?options:TextureOptions):Texture
	{
		var pixels = Bytes.alloc(width * height * 4);
		var a = Std.int(alpha * 255.0);
		var r = Std.int(((color >> 16) & 0xFF) * a / 255.0);
		var g = Std.int(((color >> 8) & 0xFF) * a / 255.0);
		var b = Std.int((color & 0xFF) * a / 255.0);

		var offset = 0;
		for (_y in 0...height)
		{
			for (_x in 0...width)
			{
				pixels.set(offset++, r);
				pixels.set(offset++, g);
				pixels.set(offset++, b);
				pixels.set(offset++, a);
			}
		}

		return fromPixels(width, height, pixels, options != null ? options : true);
	}

	/**
	 * Returns a shared 1x1 white texture for solid-color image fills.
	 */
	public static function sharedWhitePixel():Texture
	{
		if (sharedWhitePixelTexture == null || sharedWhitePixelTexture.disposed)
		{
			sharedWhitePixelTexture = fromColor(1, 1, 0xFFFFFF);
		}

		return sharedWhitePixelTexture;
	}

	/**
	 * Creates a transparent empty texture.
	 *
	 * @param width Texture width in pixels.
	 * @param height Texture height in pixels.
	 * @param premultipliedAlpha Whether the texture uses premultiplied alpha.
	 * @param optimizeForRenderToTexture Whether the texture is optimized for render-target usage.
	 * @param scale Logical content scale factor.
	 * @return Empty texture.
	 */
	public static function empty(width:Int, height:Int, premultipliedAlpha:Bool = true, optimizeForRenderToTexture:Bool = false, scale:Float = 1.0):Texture
	{
		return fromColor(width, height, 0x000000, 0.0, new TextureOptions(scale > 0.0 ? scale : 1.0, false, premultipliedAlpha, false, false, optimizeForRenderToTexture));
	}

	/**
	 * Creates a texture view into another texture.
	 *
	 * @param texture Source texture.
	 * @param region Optional sub-region in the source texture's logical coordinate space: as it is drawn, so a view into a
	 * mirrored texture shows that part of the mirrored picture.
	 * @param frame Optional untrimmed frame rectangle for the new view.
	 * @param rotated Whether the subtexture should use rotated atlas coordinates.
	 * @param flipX Whether the view mirrors the source left to right.
	 * @param flipY Whether the view mirrors the source top to bottom.
	 * @return Shared subtexture view, or `null` when the source texture is null.
	 */
	public static function fromTexture(texture:Texture, ?region:Rectangle, ?frame:Rectangle, rotated:Bool = false, flipX:Bool = false,
			flipY:Bool = false):Texture
	{
		if (texture == null) return null;
		texture.__settle();
		var source = texture.region;
		var resolvedRegion = region != null
			? new Rectangle(texture.flipX ? source.right - region.right : source.x + region.x,
				texture.flipY ? source.bottom - region.bottom : source.y + region.y, region.width, region.height)
			: source.clone();
		var view = new SubTexture(texture.data, resolvedRegion, frame, rotated, flipX != texture.flipX, flipY != texture.flipY);
		if (texture.__movable) view.cutFrom(texture);
		return view;
	}

	/**
	 * Creates a subtexture view from a region expressed in top-left page coordinates.
	 *
	 * Runtime page builders such as dynamic atlases and padded texture-book pages tend to track
	 * placements in a conventional top-left layout. This helper converts that logical page-space
	 * rectangle into the texture-space region expected by Graphaxe sampling.
	 *
	 * @param texture Source page texture.
	 * @param region Region in top-left logical page coordinates.
	 * @param frame Optional untrimmed frame rectangle for the new view.
	 * @param rotated Whether the subtexture should use rotated atlas coordinates.
	 * @param flipX Whether the view mirrors the region left to right.
	 * @param flipY Whether the view mirrors the region top to bottom.
	 * @return Shared subtexture view, or `null` when the source texture or region is null.
	 */
	public static function fromTopLeftPageRegion(texture:Texture, region:Rectangle, ?frame:Rectangle, rotated:Bool = false, flipX:Bool = false,
			flipY:Bool = false):Texture
	{
		if (texture == null || region == null) return null;
		var logicalPageHeight = texture.region != null ? texture.region.height : texture.height;
		return fromTexture(texture, new Rectangle(region.x, logicalPageHeight - region.y - region.height, region.width, region.height), frame, rotated,
			flipX, flipY);
	}

	/**
	 * Creates a subtexture view into this texture.
	 *
	 * @param region Region in this texture's logical coordinate space.
	 * @param frame Optional untrimmed frame rectangle.
	 * @return Shared subtexture.
	 */
	public function subTexture(region:Rectangle, ?frame:Rectangle):Texture
	{
		return fromTexture(this, region, frame);
	}

	/**
	 * Moves the texture to `region` (logical units) of `data`, keeping its frame, so it draws at the same logical size
	 * from other storage (a cache slot, or a smaller fallback page). The texture never owns retargeted data.
	 */
	@:allow(gx.textures)
	private function __retarget(data:TextureData, region:Rectangle, rotated:Bool = false):Void
	{
		this.data = data;
		this.region = region;
		this.rotated = rotated;
		ownsData = false;
		placements = ++__moves;
	}

	/** Has `data` and `region` be where the texture is now. */
	@:allow(gx.textures)
	private inline function __settle():Void
	{
		if (origin != null) followOrigin();
	}

	private function get_placementRevision():Int
	{
		if (origin != null) followOrigin();
		return placements;
	}

	/** What this was cut from in the end, with which it moves, or the texture itself. */
	@:allow(gx.display)
	private function __getRoot():Texture
	{
		var root = this;
		while (root.origin != null) root = root.origin;
		return root;
	}

	private function cutFrom(texture:Texture):Void
	{
		__movable = true;
		origin = texture;
		originPlacement = texture.placementRevision;
		originRotated = texture.rotated;
		originX = texture.region.x;
		originY = texture.region.y;
	}

	/** Where its origin has been moved, this goes to the same part of it. */
	private function followOrigin():Void
	{
		var placement = origin.placementRevision;
		if (placement == originPlacement || origin.region == null || region == null) return;
		if (origin.rotated != originRotated)
		{
			// It is laid out another way there, so this stays with the storage it has
			origin = null;
			return;
		}
		originPlacement = placement;
		data = origin.data;
		region = new Rectangle(region.x + origin.region.x - originX, region.y + origin.region.y - originY, region.width, region.height);
		originX = origin.region.x;
		originY = origin.region.y;
		placements = placement;
	}

	/**
	 * Disposes the texture wrapper and, when owned, the underlying native texture data.
	 */
	public function dispose():Void
	{
		if (disposed) return;

		disposed = true;
		if (ownsData && data != null)
		{
			data.__dispose();
		}

		data = null;
		frame = null;
		region = null;
		origin = null;
	}

	/**
	 * Reads the texture back into CPU bitmap data.
	 *
	 * @param includeFrame Whether trimmed frame bounds should be restored.
	 * @return CPU bitmap snapshot.
	 * @throws gx.errors.NotSupportedError When the active runtime cannot read back the texture.
	 */
	public function toBitmapData(includeFrame:Bool = false):BitmapData
	{
		__settle();
		return BitmapData.fromTexture(this, includeFrame);
	}

	/**
	 * Adds the texture's shared data to a texture-array family.
	 *
	 * This is the runtime path for grouping existing same-sized textures such as standalone
	 * animation frames. If you know the family up front, prefer passing `arrayFamilyName`
	 * through `AssetManager.loadTexture(...)` or `AssetManager.enqueueTexture(...)` while loading.
	 *
	 * @param family Target texture-array family.
	 * @param layer Optional explicit layer index. Use `-1` to append to the next free layer.
	 * @return This texture.
	 * @throws StateError If the texture has already been disposed.
	 * @throws ArgumentError If `family` is null.
	 */
	public function assignArrayFamily(family:TextureArrayFamily, layer:Int = -1):Texture
	{
		if (data == null) throw new StateError("Cannot assign an array family to a disposed texture.");
		if (family == null) throw new ArgumentError("TextureArrayFamily must not be null.");
		family.addTextureData(data, layer);
		return this;
	}

	/**
	 * Removes the texture from its assigned texture-array family, if any.
	 *
	 * @return This texture.
	 */
	public function clearArrayFamily():Texture
	{
		if (data != null && data.arrayFamily != null)
		{
			data.arrayFamily.removeTextureData(data);
		}

		return this;
	}

	private inline function get_multiBatchPriority():Int
	{
		return data != null ? data.multiBatchPriority : 0;
	}

	private inline function set_multiBatchPriority(value:Int):Int
	{
		if (data != null) data.multiBatchPriority = value;
		return data != null ? data.multiBatchPriority : 0;
	}

	/**
	 * Writes this texture's UV coordinates into a quad-style vertex layout.
	 *
	 * @param vertexData Vertex data containing at least four consecutive vertices.
	 * @param vertexID First vertex index to populate.
	 */
	public function setupTextureCoordinates(vertexData:VertexData, vertexID:Int = 0):Void
	{
		if (vertexData == null) return;

		if (rotated)
		{
			vertexData.setTexCoords(vertexID, u2, v1);
			vertexData.setTexCoords(vertexID + 1, u2, v2);
			vertexData.setTexCoords(vertexID + 2, u1, v2);
			vertexData.setTexCoords(vertexID + 3, u1, v1);
		}
		else
		{
			vertexData.setTexCoords(vertexID, u1, v1);
			vertexData.setTexCoords(vertexID + 1, u2, v1);
			vertexData.setTexCoords(vertexID + 2, u2, v2);
			vertexData.setTexCoords(vertexID + 3, u1, v2);
		}
	}

	private function get_frameX():Float
	{
		return frame != null ? frame.x : 0.0;
	}

	private function get_frameY():Float
	{
		return frame != null ? frame.y : 0.0;
	}

	private function get_frameWidth():Float
	{
		return frame != null ? frame.width : trimmedWidth;
	}

	private function get_frameHeight():Float
	{
		return frame != null ? frame.height : trimmedHeight;
	}

	private inline function get_trimmedWidth():Float
	{
		return rotated ? region.height : region.width;
	}

	private inline function get_trimmedHeight():Float
	{
		return rotated ? region.width : region.height;
	}


	@:suppressWarnings
	private inline function get_nativeWidth():Int
	{
		var ret = data != null ? data.width : 0;
		return ret;
	}

	private inline function get_nativeHeight():Int
	{
		var ret = data != null ? data.height : 0;
		return ret;
	}

	private inline function get_scale():Float
	{
		return resolveScale(data);
	}

	private inline function get_width():Float
	{
		return frameWidth;
	}

	private inline function get_height():Float
	{
		return frameHeight;
	}

	// A mirrored texture swaps its coordinates, so whatever draws from them draws it mirrored. A rotated region lies on
	// its side: its U runs down the picture and its V across, and the flips follow.
	private inline function get_u1():Float
	{
		return edgeU(rotated ? flipY : flipX);
	}

	private inline function get_v1():Float
	{
		return edgeV(rotated ? flipX : flipY);
	}

	private inline function get_u2():Float
	{
		return edgeU(!(rotated ? flipY : flipX));
	}

	private inline function get_v2():Float
	{
		return edgeV(!(rotated ? flipX : flipY));
	}

	private function edgeU(far:Bool):Float
	{
		__settle();
		var scaleFactor = resolveScale(data);
		return (far ? region.x * scaleFactor + region.width * scaleFactor : region.x * scaleFactor) / data.width;
	}

	private function edgeV(far:Bool):Float
	{
		__settle();
		var scaleFactor = resolveScale(data);
		var v = (far ? region.y * scaleFactor + region.height * scaleFactor : region.y * scaleFactor) / data.height;
		return data.isStoredBottomUp() ? 1.0 - v : v;
	}

	private static function resolveOptions(premultipliedAlphaOrOptions:Dynamic, options:TextureOptions):TextureOptions
	{
		var resolved = options != null ? options.clone() : null;
		if (resolved == null && premultipliedAlphaOrOptions != null && Std.isOfType(premultipliedAlphaOrOptions, TextureOptions))
		{
			resolved = cast premultipliedAlphaOrOptions;
		}
		if (resolved == null) resolved = new TextureOptions();

		if (premultipliedAlphaOrOptions != null && !Std.isOfType(premultipliedAlphaOrOptions, TextureOptions))
		{
			resolved.premultipliedAlpha = cast premultipliedAlphaOrOptions;
		}

		return resolved;
	}

	private static inline function resolveScale(data:TextureData):Float
	{
		if (data != null && data.options != null && data.options.scale > 0.0)
		{
			return data.options.scale;
		}

		return 1.0;
	}
}
