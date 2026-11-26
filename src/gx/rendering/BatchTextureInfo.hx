package gx.rendering;

import lime.utils.Float32Array;
import gx.textures.Texture;
import gx.textures.TextureArrayFamily;

@:dox(hide)
class BatchTextureInfo
{
	public var arrayFamilies:Array<TextureArrayFamily>;
	public var arrayFamily:TextureArrayFamily;
	public var mode:TextureBatchMode;
	public var secondarySelectorCount:Int;
	public var secondarySelectorData:Float32Array;
	public var selectorData:Float32Array;
	public var selectorCount:Int;
	public var texture:Texture;
	public var textures:Array<Texture>;
	/** Explicit stable-source contract, never inferred from backend sampler/layer selectors. */
	public var sourceLocalSelectors:Bool = false;
	/** Optional six floats per vertex: min UV, max UV, logical texel scale.
	 * Bounds are source texel centers in the submitted backing's UV space. */
	public var samplingData:Float32Array;
	public var samplingVertexCount:Int = 0;
	/** How each of `textures`, or of `arrayFamilies`, is sampled. Without it, all are as the draw says. */
	public var samplers:Array<SamplerState>;

	public function new(mode:TextureBatchMode, ?texture:Texture, ?textures:Array<Texture>, ?selectorData:Float32Array, selectorCount:Int = 0,
			?arrayFamily:TextureArrayFamily, ?arrayFamilies:Array<TextureArrayFamily>, ?secondarySelectorData:Float32Array, secondarySelectorCount:Int = 0)
	{
		setTo(mode, texture, textures, selectorData, selectorCount, arrayFamily, arrayFamilies, secondarySelectorData, secondarySelectorCount);
	}

	/**
	 * Describes another batch with this object, every field set again (sampling and the source-local contract
	 * cleared): the batcher reuses one per flush rather than making one per draw call. A render context reads it only
	 * during the draw call it's passed to.
	 */
	public function setTo(mode:TextureBatchMode, ?texture:Texture, ?textures:Array<Texture>, ?selectorData:Float32Array, selectorCount:Int = 0,
			?arrayFamily:TextureArrayFamily, ?arrayFamilies:Array<TextureArrayFamily>, ?secondarySelectorData:Float32Array,
			secondarySelectorCount:Int = 0):BatchTextureInfo
	{
		this.mode = mode;
		this.texture = texture;
		this.textures = textures;
		this.selectorData = selectorData;
		this.selectorCount = selectorCount;
		this.arrayFamily = arrayFamily;
		this.arrayFamilies = arrayFamilies;
		this.secondarySelectorData = secondarySelectorData;
		this.secondarySelectorCount = secondarySelectorCount;
		sourceLocalSelectors = false;
		samplingData = null;
		samplingVertexCount = 0;
		samplers = null;
		return this;
	}

	/** Lets go of everything it named (after the draw), so a reused one keeps no texture or buffer alive. */
	public inline function release():Void
	{
		setTo(TextureBatchMode.SINGLE);
	}

	public static inline function single(?texture:Texture):BatchTextureInfo
	{
		return new BatchTextureInfo(TextureBatchMode.SINGLE, texture);
	}

	public static inline function multiSampler(textures:Array<Texture>, selectorData:Float32Array, selectorCount:Int):BatchTextureInfo
	{
		return new BatchTextureInfo(TextureBatchMode.MULTI_SAMPLER, null, textures, selectorData, selectorCount);
	}

	/** Retained source-local packet. Each selector names an original texture; UVs refer
	 * to that texture's root data, not a managed page. Every triangle must use one source.
	 * The batcher may remap/split outgoing geometry without editing this descriptor or
	 * its buffers. Authored sampler/array descriptors retain their existing contract. */
	public static function sourceLocal(textures:Array<Texture>, sourceSelectors:Float32Array, vertexCount:Int):BatchTextureInfo
	{
		var info = multiSampler(textures, sourceSelectors, vertexCount);
		info.sourceLocalSelectors = true;
		return info;
	}

	public static inline function textureArray(family:TextureArrayFamily, selectorData:Float32Array, selectorCount:Int):BatchTextureInfo
	{
		return new BatchTextureInfo(TextureBatchMode.TEXTURE_ARRAY, null, null, selectorData, selectorCount, family);
	}

	public static inline function multiArraySampler(textures:Array<Texture>, families:Array<TextureArrayFamily>, selectorData:Float32Array, selectorCount:Int,
			layerSelectorData:Float32Array, layerSelectorCount:Int):BatchTextureInfo
	{
		return new BatchTextureInfo(TextureBatchMode.MULTI_ARRAY_SAMPLER, null, textures, selectorData, selectorCount, null, families, layerSelectorData,
			layerSelectorCount);
	}

	/** How one of its textures or families is sampled, where the draw says `otherwise`. */
	public inline function samplerAt(index:Int, otherwise:SamplerState):SamplerState
	{
		return samplers != null && index < samplers.length ? samplers[index] : otherwise;
	}

	public inline function hasTexture():Bool
	{
		return switch (mode)
		{
			case TextureBatchMode.SINGLE: texture != null;
			case TextureBatchMode.MULTI_SAMPLER: textures != null && textures.length > 0;
			case TextureBatchMode.TEXTURE_ARRAY: arrayFamily != null;
			case TextureBatchMode.MULTI_ARRAY_SAMPLER: arrayFamilies != null && arrayFamilies.length > 0;
			default: false;
		}
	}
}
