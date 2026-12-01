package gx.textures;

import haxe.ds.ObjectMap;
import gx.assets.PackedTextureVariantFamily;
import gx.errors.ArgumentError;
import gx.rendering.RenderContext;

/**
 * Groups compatible textures into a texture-array family for array-texture rendering paths.
 *
 * This is a good fit for compatible standalone animation frames or character pages that should
 * batch together without first being repacked into an atlas.
 *
 * Families track membership only; they never own or dispose the underlying textures. A family is
 * either raw or compressed for its entire lifetime, and compressed members must all share one
 * native format and mip layout.
 */
class TextureArrayFamily
{
	private var layers:Array<TextureData> = [];

	/**
	 * How many layers its storage is made with, and so how many textures can join without any being sent to the graphics
	 * card again: only the new one is. With `0` it has as many as have joined, and one more makes it anew.
	 */
	public var capacity(default, null):Int;
	/** Shared packed-texture family required by compressed members, or `null` for raw families. */
	public var compressedFamily(default, null):PackedTextureVariantFamily;
	/** Shared byte size per layer across every compressed family member. */
	public var compressedBytesPerLayer(default, null):Int = 0;
	/** Shared compressed GL internal format required by compressed members. */
	public var compressedInternalFormat(default, null):Int = -1;
	/** Shared compressed mip byte sizes required by compressed members. */
	public var compressedLevelByteSizes(default, null):Array<Int> = [];
	/** Shared compressed mip heights required by compressed members. */
	public var compressedLevelHeights(default, null):Array<Int> = [];
	/** Shared compressed mip count required by compressed members. */
	public var compressedMipLevelCount(default, null):Int = 0;
	/** Shared compressed mip widths required by compressed members. */
	public var compressedLevelWidths(default, null):Array<Int> = [];
	/** Shared native height required by all family members. */
	public var height(default, null):Int = -1;
	/** Stable family identifier used by render contexts and materials. */
	public var id(default, null):String;
	/** Number of allocated family layers, including empty slots: {@link capacity}, or more if more were added. */
	public var layerCount(get, never):Int;
	/** Shared mip-mapping policy required by all family members. */
	public var mipMapping(default, null):Bool = false;
	/**
	 * How many layers make it worth drawing the family's textures from its array. With fewer, they are drawn as any
	 * other textures are, so they can share a draw with textures outside the family, which an array can't.
	 */
	public var minimumLayers:Int = 1;
	/** Shared premultiplied-alpha mode required by all family members. */
	public var premultipliedAlpha(default, null):Bool = true;
	/** Shared native width required by all family members. */
	public var width(default, null):Int = -1;

	/**
	 * Creates an empty texture-array family.
	 *
	 * @param id Stable family identifier.
	 * @param capacity How many layers its storage is made with (see {@link capacity}).
	 * @throws ArgumentError If `id` is empty or `capacity` is negative.
	 */
	public function new(id:String, capacity:Int = 0)
	{
		if (id == null || id.length == 0) throw new ArgumentError("TextureArrayFamily id must not be empty.");
		if (capacity < 0) throw new ArgumentError("TextureArrayFamily capacity must not be negative.");
		this.id = id;
		this.capacity = capacity;
	}

	/**
	 * Adds a texture to the family.
	 *
	 * @param texture Texture whose shared data should join the family.
	 * @param layer Optional explicit family layer, or `-1` to use the next free layer.
	 * @return Assigned layer index.
	 * @throws ArgumentError If `texture` is null or incompatible with the family.
	 */
	public function addTexture(texture:Texture, layer:Int = -1):Int
	{
		if (texture == null || texture.data == null) throw new ArgumentError("TextureArrayFamily texture must not be null.");
		return addTextureData(texture.data, layer);
	}

	/**
	 * Adds texture data to the family.
	 *
	 * @param data Shared texture payload.
	 * @param layer Optional explicit family layer, or `-1` to use the next free layer.
	 * @return Assigned layer index.
	 * @throws ArgumentError If `data` is null or does not match the family's size, alpha policy, or
	 * raw/compressed layout contract.
	 */
	public function addTextureData(data:TextureData, layer:Int = -1):Int
	{
		if (data == null) throw new ArgumentError("TextureArrayFamily data must not be null.");
		var affectedContexts = collectAffectedContexts(data);

		if (width < 0)
		{
			configureCompatibility(data);
		}
		else
		{
			validateCompatibleData(data);
		}

		var resolvedLayer = layer >= 0 ? layer : findNextLayer();
		if (resolvedLayer < 0) throw new ArgumentError("TextureArrayFamily layer must be non-negative.");
		ensureLayerCapacity(resolvedLayer + 1);

		var previous = layers[resolvedLayer];
		if (previous != null && previous != data)
		{
			previous.__setArrayFamily(null, -1);
		}

		if (data.arrayFamily != null && data.arrayFamily != this)
		{
			data.arrayFamily.removeTextureData(data);
		}

		layers[resolvedLayer] = data;
		data.__setArrayFamily(this, resolvedLayer);
		invalidateContexts(affectedContexts);
		return resolvedLayer;
	}

	/**
	 * Publishes a validated cohort into an empty family in one operation. No source ownership
	 * transfer; existing placements are rejected. Validation precedes membership changes and
	 * context invalidation occurs once, avoiding repeated scans/invalidation while building arrays.
	 */
	public function addTextureDataBatch(data:Array<TextureData>):Void {
		if (layers.length != 0 || width >= 0) throw new ArgumentError("TextureArrayFamily batch requires an unconfigured empty family.");
		if (data == null || data.length == 0) throw new ArgumentError("TextureArrayFamily batch must not be empty.");
		var validation = new TextureArrayFamily(id + "@validation"), seen = new ObjectMap<TextureData,Bool>();
		var contexts = new ObjectMap<RenderContext,Bool>();
		for (member in data) {
			if (member == null || member.disposed || member.arrayFamily != null || seen.exists(member))
				throw new ArgumentError("TextureArrayFamily batch members must be live, unique and unassigned.");
			if (validation.width < 0) validation.configureCompatibility(member); else validation.validateCompatibleData(member);
			seen.set(member,true); addDataContexts(contexts,member);
		}
		configureCompatibility(data[0]); layers = data.copy();
		for (index in 0...layers.length) layers[index].__setArrayFamily(this,index);
		invalidateContexts(contexts);
	}

	/** Clears family membership without disposing the underlying textures. */
	public function dispose():Void
	{
		var affectedContexts = collectAffectedContexts();
		for (index in 0...layers.length)
		{
			var data = layers[index];
			if (data != null && data.arrayFamily == this)
			{
				data.__setArrayFamily(null, -1);
			}
		}

		// Families only track membership. They never own or dispose the texture
		// data they group together.
		invalidateContexts(affectedContexts);
		layers = [];
		compressedFamily = null;
		compressedBytesPerLayer = 0;
		compressedInternalFormat = -1;
		compressedLevelByteSizes = [];
		compressedLevelHeights = [];
		compressedMipLevelCount = 0;
		compressedLevelWidths = [];
		width = -1;
		height = -1;
	}

	/** @return `true` when the family stores compressed texture members. */
	public inline function isCompressedFamily():Bool
	{
		return compressedFamily != null;
	}

	/**
	 * Returns the texture payload assigned to a family layer.
	 *
	 * @param layer Family layer index.
	 * @return Shared texture payload, or `null` when the layer is empty or out of range.
	 */
	public function getTextureDataAt(layer:Int):TextureData
	{
		return layer >= 0 && layer < layers.length ? layers[layer] : null;
	}

	/**
	 * Removes a texture from the family.
	 *
	 * @param texture Texture to remove.
	 */
	public function removeTexture(texture:Texture):Void
	{
		if (texture != null && texture.data != null)
		{
			removeTextureData(texture.data);
		}
	}

	/**
	 * Removes raw texture data from the family.
	 *
	 * @param data Shared texture payload to remove.
	 */
	public function removeTextureData(data:TextureData):Void
	{
		if (data == null || data.arrayFamily != this || data.arrayFamilyLayer < 0 || data.arrayFamilyLayer >= layers.length) return;
		var affectedContexts = collectAffectedContexts(data);
		layers[data.arrayFamilyLayer] = null;
		data.__setArrayFamily(null, -1);
		invalidateContexts(affectedContexts);
	}

	private function get_layerCount():Int
	{
		return layers.length > capacity ? layers.length : capacity;
	}

	/**
	 * Explicitly reclaims empty trailing layer slots without moving live members.
	 *
	 * Returns the removed slot count. Interior holes remain available for reuse by
	 * addTextureData; compacting them would invalidate live layer selectors. This is
	 * opt-in because shrinking storage can require a backend array reallocation.
	 */
	public function trimEmptyTail():Int
	{
		var retained = layers.length;
		while (retained > 0 && layers[retained - 1] == null) retained--;
		var removed = layers.length - retained;
		if (removed == 0) return 0;
		var affectedContexts = collectAffectedContexts();
		layers.resize(retained);
		invalidateContexts(affectedContexts);
		return removed;
	}

	private function findNextLayer():Int
	{
		for (index in 0...layers.length)
		{
			if (layers[index] == null) return index;
		}

		return layers.length;
	}

	private function ensureLayerCapacity(required:Int):Void
	{
		while (layers.length < required)
		{
			layers.push(null);
		}
	}

	private function requireReloadableData(data:TextureData):Void
	{
		if (data.uploadOnly && !TexturePayloadSnapshot.canBorrow(data))
			throw new ArgumentError("Source-backed array storage requires a live bounded reload recipe.");
	}

	private function configureCompatibility(data:TextureData):Void
	{
		requireReloadableData(data);
		width = data.width;
		height = data.height;
		premultipliedAlpha = data.premultipliedAlpha;
		mipMapping = data.usesMipMapping();

		if (!data.isCompressed())
		{
			compressedFamily = null;
			compressedBytesPerLayer = 0;
			compressedInternalFormat = -1;
			compressedLevelByteSizes = [];
			compressedLevelHeights = [];
			compressedMipLevelCount = 0;
			compressedLevelWidths = [];
			return;
		}

		if(data.uploadOnly) {
			var spec=data.uploadSpec;
			compressedFamily=spec.family;compressedInternalFormat=spec.internalFormat;compressedBytesPerLayer=spec.byteLength;
			compressedMipLevelCount=1;compressedLevelWidths=[spec.width];compressedLevelHeights=[spec.height];compressedLevelByteSizes=[spec.byteLength];
			return;
		}
		var payload = data.compressed;
		var levels = payload != null && payload.levels != null ? payload.levels : [];
		compressedFamily = payload != null ? payload.family : null;
		compressedBytesPerLayer = payload != null ? payload.totalBytes : 0;
		compressedInternalFormat = payload != null ? payload.internalFormat : -1;
		compressedLevelByteSizes = [];
		compressedLevelHeights = [];
		compressedMipLevelCount = levels.length;
		compressedLevelWidths = [];
		for (level in levels)
		{
			compressedLevelWidths.push(level != null ? level.width : 0);
			compressedLevelHeights.push(level != null ? level.height : 0);
			compressedLevelByteSizes.push(level != null ? level.byteLength : 0);
		}
	}

	private function validateCompatibleData(data:TextureData):Void
	{
		requireReloadableData(data);
		if (data.width != width || data.height != height)
		{
			throw new ArgumentError("TextureArrayFamily members must all share the same native dimensions.");
		}
		if (data.premultipliedAlpha != premultipliedAlpha)
		{
			throw new ArgumentError("TextureArrayFamily members must all share the same premultiplied alpha mode.");
		}
		if (data.usesMipMapping() != mipMapping)
		{
			throw new ArgumentError("TextureArrayFamily members must all share the same mip-mapping mode.");
		}

		var dataIsCompressed = data.isCompressed();
		if (dataIsCompressed != isCompressedFamily())
		{
			throw new ArgumentError("TextureArrayFamily members must not mix raw and compressed textures.");
		}
		if (!dataIsCompressed) return;
		if(data.uploadOnly) {
			var spec=data.uploadSpec;
			if(spec.family!=compressedFamily || spec.internalFormat!=compressedInternalFormat || compressedMipLevelCount!=1
				|| spec.byteLength!=compressedBytesPerLayer)
				throw new ArgumentError("Source-backed array member changed compressed layout.");
			return;
		}

		var payload = data.compressed;
		var levels = payload != null && payload.levels != null ? payload.levels : [];
		if (payload == null || payload.family != compressedFamily)
		{
			throw new ArgumentError("Compressed TextureArrayFamily members must all share the same packed texture family.");
		}
		if (payload.internalFormat != compressedInternalFormat)
		{
			throw new ArgumentError("Compressed TextureArrayFamily members must all share the same GL internal format.");
		}
		if (levels.length != compressedMipLevelCount)
		{
			throw new ArgumentError("Compressed TextureArrayFamily members must all share the same mip count.");
		}
		if (payload.totalBytes != compressedBytesPerLayer)
		{
			throw new ArgumentError("Compressed TextureArrayFamily members must all share the same encoded byte layout.");
		}

		for (index in 0...levels.length)
		{
			var level = levels[index];
			var levelWidth = level != null ? level.width : 0;
			var levelHeight = level != null ? level.height : 0;
			var levelBytes = level != null ? level.byteLength : 0;
			if (levelWidth != compressedLevelWidths[index] || levelHeight != compressedLevelHeights[index] || levelBytes != compressedLevelByteSizes[index])
			{
				throw new ArgumentError("Compressed TextureArrayFamily members must all share the same mip layout.");
			}
		}
	}

	private function collectAffectedContexts(?extraData:TextureData):ObjectMap<RenderContext, Bool>
	{
		var contexts:ObjectMap<RenderContext, Bool> = new ObjectMap();
		for (data in layers)
		{
			addDataContexts(contexts, data);
		}

		addDataContexts(contexts, extraData);

		return contexts;
	}

	private function addDataContexts(contexts:ObjectMap<RenderContext, Bool>, data:TextureData):Void
	{
		if (contexts == null || data == null) return;
		var dataContexts = data.__snapshotContexts();
		for (context in dataContexts)
		{
			if (context != null)
			{
				contexts.set(context, true);
			}
		}
	}

	private function invalidateContexts(contexts:ObjectMap<RenderContext, Bool>):Void
	{
		if (contexts == null) return;
		for (context in contexts.keys())
		{
			if (context != null)
			{
				context.invalidateTextureArrayFamily(this);
			}
		}
	}
}
