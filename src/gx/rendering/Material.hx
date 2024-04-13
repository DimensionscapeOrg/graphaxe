package gx.rendering;

import lime.utils.Float32Array;
import lime.utils.UInt16Array;
import gx.errors.ArgumentError;
import gx.math.Matrix;
import gx.textures.Texture;
import gx.textures.TextureSmoothing;

/**
 * Base material shared by meshes and mesh batches.
 *
 * Materials own sampling state and optional texture bindings, and control whether two drawables can
 * batch together safely.
 */
class Material
{
	/** Texture sampling configuration. */
	public var samplerState(default, null):SamplerState;
	/** Primary texture bound to the material. */
	public var texture(get, set):Texture;
	/** Convenience access to {@link samplerState}.repeat. */
	public var textureRepeat(get, set):Bool;
	/** Convenience access to {@link samplerState}.smoothing. */
	public var textureSmoothing(get, set):TextureSmoothing;
	/** Vertex format expected by this material. */
	public var vertexFormat(get, never):VertexDataFormat;

	private var _isBaseMaterialClass:Bool;
	private var _materialClass:Class<Dynamic>;
	private var _ownerMaterialInvalidation:Void->Void;
	private var _texture:Texture;

	/**
	 * Creates a material.
	 *
	 * @param texture Optional primary texture.
	 */
	public function new(?texture:Texture)
	{
		_materialClass = Type.getClass(this);
		_isBaseMaterialClass = _materialClass == Material;
		_texture = texture;
		samplerState = new SamplerState();
	}

	/**
	 * Returns whether this material can batch with another material.
	 *
	 * @param other Candidate material.
	 * @return `true` when texture source and material state are compatible.
	 */
	public function canBatchWith(other:Material):Bool
	{
		if (other == null) return false;
		return hasSameTextureSource(other)
			&& canShareBatchMaterialWith(other);
	}

	/**
	 * Returns whether two materials can share the same batch payload.
	 *
	 * Subclasses extend this to compare shader state or special render settings.
	 *
	 * @param other Candidate material.
	 * @return `true` when both materials can share batch state.
	 */
	public function canShareBatchMaterialWith(other:Material):Bool
	{
		if (other == null) return false;
		return hasSameMaterialType(other)
			&& getVertexFormat().matches(other.getVertexFormat())
			&& samplerState.equals(other.samplerState);
	}

	/** @return Stable identity for the material's primary texture source. */
	public inline function getTextureIdentity():Dynamic
	{
		return getTextureIdentityFor(_texture);
	}

	/** @return `true` when both materials reference the same primary texture source. */
	public inline function hasSameTextureSource(other:Material):Bool
	{
		return other != null && getTextureIdentityFor(_texture) == getTextureIdentityFor(other._texture);
	}

	/** @return Whether the material supports automatic texture batching. */
	public function supportsAutomaticTextureBatching():Bool
	{
		return supportsSingleFastPath();
	}

	/** @return Number of extra reserved texture slots beyond the primary texture. */
	public function getReservedTextureSlotCount():Int
	{
		return 0;
	}

	/** @return Whether batch scale must match exactly for this material type. */
	public function requiresMatchingBatchRenderScale():Bool
	{
		return false;
	}

	/**
	 * Returns the batch render scale used when comparing batch compatibility.
	 *
	 * @param transform Local-to-parent transform.
	 * @param projection Optional 3D projection.
	 * @return Effective render scale.
	 */
	public function getBatchRenderScale(transform:Matrix, ?projection:Projection3D):Float
	{
		return 1.0;
	}

	/** @return Deep copy of the material. */
	public function clone():Material
	{
		var clone:Material = _materialClass != null ? Type.createInstance(_materialClass, []) : new Material();
		clone.copyFrom(this);
		return clone;
	}

	/**
	 * Copies another material into this material.
	 *
	 * @param other Source material.
	 */
	public function copyFrom(other:Material):Void
	{
		if (other == null) return;
		_texture = other._texture;
		samplerState.copyFrom(other.samplerState);
	}

	/** @return `true` when the material has the exact runtime class. */
	public inline function hasExactMaterialClass(materialClass:Class<Dynamic>):Bool
	{
		return _materialClass == materialClass;
	}

	/** @return `true` when both materials share the same runtime material type. */
	public inline function hasSameMaterialType(other:Material):Bool
	{
		return other != null && _materialClass == other._materialClass;
	}

	/** @return Whether the material can use the renderer's single-texture fast path. */
	public inline function supportsSingleFastPath():Bool
	{
		return _isBaseMaterialClass && getVertexFormat().isStandard();
	}

	/** @return Vertex format expected by this material. */
	public function getVertexFormat():VertexDataFormat
	{
		return VertexDataFormat.STANDARD;
	}

	/**
	 * Whether MeshBatch may write standard position/UV/straight-RGBA quads directly.
	 * Custom materials opt in only when bypassing their vertex/index copy hooks is safe.
	 */
	public function supportsDirectQuadWriting():Bool
	{
		return _isBaseMaterialClass && getVertexFormat().isStandard();
	}

	/** @return Whether vertex colors supplied to this material are already premultiplied. */
	public function usesPremultipliedVertexColor():Bool
	{
		return true;
	}

	/** @return Whether the material uses the SDF shader path. */
	public function isSdfMaterial():Bool
	{
		return false;
	}

	/** @return Whether the material uses the programmable shader-material path. */
	public function isShaderMaterial():Bool
	{
		return false;
	}

	/**
	 * Copies index data into a raw index buffer.
	 *
	 * @param source Source index data.
	 * @param target Destination raw index buffer.
	 * @param targetIndexID First destination index.
	 * @param vertexOffset Vertex offset added to each copied index.
	 */
	public function copyIndexDataToRaw(source:IndexData, target:UInt16Array, targetIndexID:Int, vertexOffset:Int):Void
	{
		for (indexID in 0...source.numIndices)
		{
			target[targetIndexID + indexID] = source.rawData[indexID] + vertexOffset;
		}
	}

	/**
	 * Copies vertex data into a raw vertex buffer using a 2D transform and alpha multiplier.
	 *
	 * @param source Source vertex data.
	 * @param target Destination raw vertex buffer.
	 * @param targetVertexID First destination vertex.
	 * @param transform Local-to-parent transform.
	 * @param alpha Additional alpha multiplier.
	 */
	public function copyVertexDataToRaw(source:VertexData, target:Float32Array, targetVertexID:Int, transform:Matrix, alpha:Float):Void
	{
		var format = validateVertexDataFormat(source);
		var position = format.requireAttribute(VertexDataFormat.ATTRIBUTE_POSITION);
		var texCoords = format.requireAttribute(VertexDataFormat.ATTRIBUTE_TEX_COORDS);
		var color = format.requireAttribute(VertexDataFormat.ATTRIBUTE_COLOR);
		if (position.size < 2) throw new ArgumentError("Material vertex format requires a vec2 position attribute.");
		if (texCoords.size < 2) throw new ArgumentError("Material vertex format requires a vec2 texCoords attribute.");
		if (color.size < 4) throw new ArgumentError("Material vertex format requires a vec4 color attribute.");

		var stride = format.stride;
		var targetOffset = targetVertexID * stride;
		var sourceRaw = source.rawData;
		var offset = targetOffset;
		var premultiplyVertexColor = usesPremultipliedVertexColor();

		for (vertexID in 0...source.numVertices)
		{
			var sourceOffset = vertexID * stride;
			var x = sourceRaw[sourceOffset + position.offset];
			var y = sourceRaw[sourceOffset + position.offset + 1];
			var vertexAlpha = sourceRaw[sourceOffset + color.offset + 3] * alpha;

			copyVertexFloats(sourceRaw, sourceOffset, target, offset, stride);
			target[offset + position.offset] = transform.a * x + transform.c * y + transform.tx;
			target[offset + position.offset + 1] = transform.b * x + transform.d * y + transform.ty;
			target[offset + texCoords.offset] = sourceRaw[sourceOffset + texCoords.offset];
			target[offset + texCoords.offset + 1] = sourceRaw[sourceOffset + texCoords.offset + 1];
			target[offset + color.offset] = premultiplyVertexColor ? sourceRaw[sourceOffset + color.offset] * vertexAlpha : sourceRaw[sourceOffset + color.offset];
			target[offset + color.offset + 1] = premultiplyVertexColor ? sourceRaw[sourceOffset + color.offset + 1] * vertexAlpha : sourceRaw[sourceOffset + color.offset + 1];
			target[offset + color.offset + 2] = premultiplyVertexColor ? sourceRaw[sourceOffset + color.offset + 2] * vertexAlpha : sourceRaw[sourceOffset + color.offset + 2];
			target[offset + color.offset + 3] = vertexAlpha;
			offset += stride;
		}
	}

	/**
	 * Specialized quad copy path for four-vertex meshes.
	 *
	 * @param source Source vertex data.
	 * @param target Destination raw vertex buffer.
	 * @param targetVertexID First destination vertex.
	 * @param transform Local-to-parent transform.
	 * @param alpha Additional alpha multiplier.
	 */
	public function copyQuadVertexDataToRaw(source:VertexData, target:Float32Array, targetVertexID:Int, transform:Matrix, alpha:Float):Void
	{
		validateVertexDataFormat(source);
		if (!source.format.isStandard())
		{
			copyVertexDataToRaw(source, target, targetVertexID, transform, alpha);
			return;
		}

		var sourceRaw = source.rawData;
		var targetOffset = targetVertexID * VertexData.ELEMENTS_PER_VERTEX;

		writeQuadVertex(sourceRaw, 0, target, targetOffset, transform, alpha);
		writeQuadVertex(sourceRaw, VertexData.ELEMENTS_PER_VERTEX, target, targetOffset + VertexData.ELEMENTS_PER_VERTEX, transform, alpha);
		writeQuadVertex(sourceRaw, VertexData.ELEMENTS_PER_VERTEX * 2, target, targetOffset + VertexData.ELEMENTS_PER_VERTEX * 2, transform, alpha);
		writeQuadVertex(sourceRaw, VertexData.ELEMENTS_PER_VERTEX * 3, target, targetOffset + VertexData.ELEMENTS_PER_VERTEX * 3, transform, alpha);
	}

	/**
	 * Copies vertex data through an optional projection transform.
	 *
	 * @param source Source vertex data.
	 * @param target Destination raw vertex buffer.
	 * @param targetVertexID First destination vertex.
	 * @param transform Local-to-parent transform.
	 * @param alpha Additional alpha multiplier.
	 * @param projection Optional 3D projection.
	 */
	public function copyProjectedVertexDataToRaw(source:VertexData, target:Float32Array, targetVertexID:Int, transform:Matrix, alpha:Float, projection:Projection3D):Void
	{
		if (projection == null)
		{
			copyVertexDataToRaw(source, target, targetVertexID, transform, alpha);
			return;
		}

		var format = validateVertexDataFormat(source);
		var position = format.requireAttribute(VertexDataFormat.ATTRIBUTE_POSITION);
		var texCoords = format.requireAttribute(VertexDataFormat.ATTRIBUTE_TEX_COORDS);
		var color = format.requireAttribute(VertexDataFormat.ATTRIBUTE_COLOR);
		if (position.size < 2) throw new ArgumentError("Material vertex format requires a vec2 position attribute.");
		if (texCoords.size < 2) throw new ArgumentError("Material vertex format requires a vec2 texCoords attribute.");
		if (color.size < 4) throw new ArgumentError("Material vertex format requires a vec4 color attribute.");

		var stride = format.stride;
		var targetOffset = targetVertexID * stride;
		var sourceRaw = source.rawData;
		var offset = targetOffset;
		var premultiplyVertexColor = usesPremultipliedVertexColor();

		for (vertexID in 0...source.numVertices)
		{
			var sourceOffset = vertexID * stride;
			var vertexAlpha = sourceRaw[sourceOffset + color.offset + 3] * alpha;

			copyVertexFloats(sourceRaw, sourceOffset, target, offset, stride);
			projection.writeProjectedPosition(target, offset + position.offset, transform, sourceRaw[sourceOffset + position.offset], sourceRaw[sourceOffset + position.offset + 1]);
			target[offset + texCoords.offset] = sourceRaw[sourceOffset + texCoords.offset];
			target[offset + texCoords.offset + 1] = sourceRaw[sourceOffset + texCoords.offset + 1];
			target[offset + color.offset] = premultiplyVertexColor ? sourceRaw[sourceOffset + color.offset] * vertexAlpha : sourceRaw[sourceOffset + color.offset];
			target[offset + color.offset + 1] = premultiplyVertexColor ? sourceRaw[sourceOffset + color.offset + 1] * vertexAlpha : sourceRaw[sourceOffset + color.offset + 1];
			target[offset + color.offset + 2] = premultiplyVertexColor ? sourceRaw[sourceOffset + color.offset + 2] * vertexAlpha : sourceRaw[sourceOffset + color.offset + 2];
			target[offset + color.offset + 3] = vertexAlpha;
			offset += stride;
		}
	}

	/**
	 * Copies vertices into another {@link VertexData} buffer.
	 *
	 * @param source Source vertex data.
	 * @param target Destination vertex data.
	 * @param targetVertexID First destination vertex.
	 * @param transform Optional transform applied while copying.
	 * @param alpha Additional alpha multiplier.
	 */
	public function copyVertexDataToTarget(source:VertexData, target:VertexData, targetVertexID:Int, ?transform:Matrix, alpha:Float = 1.0):Void
	{
		var format = validateVertexDataFormat(source);
		if (!format.matches(target != null ? target.format : null))
		{
			throw new ArgumentError("Material.copyVertexDataToTarget() requires matching source and target vertex formats.");
		}

		var requiredVertices = targetVertexID + source.numVertices;
		if (target.numVertices < requiredVertices)
		{
			target.setNumVertices(requiredVertices);
		}

		var targetRaw = target.rawData;
		var sourceRaw = source.rawData;
		var position = format.requireAttribute(VertexDataFormat.ATTRIBUTE_POSITION);
		var texCoords = format.requireAttribute(VertexDataFormat.ATTRIBUTE_TEX_COORDS);
		var color = format.requireAttribute(VertexDataFormat.ATTRIBUTE_COLOR);
		if (position.size < 2) throw new ArgumentError("Material vertex format requires a vec2 position attribute.");
		if (texCoords.size < 2) throw new ArgumentError("Material vertex format requires a vec2 texCoords attribute.");
		if (color.size < 4) throw new ArgumentError("Material vertex format requires a vec4 color attribute.");

		var stride = format.stride;
		var offset = targetVertexID * stride;
		var useTransform = transform != null;

		for (vertexID in 0...source.numVertices)
		{
			var sourceOffset = vertexID * stride;
			var x = sourceRaw[sourceOffset + position.offset];
			var y = sourceRaw[sourceOffset + position.offset + 1];
			var vertexAlpha = sourceRaw[sourceOffset + color.offset + 3] * alpha;

			copyVertexFloats(sourceRaw, sourceOffset, targetRaw, offset, stride);

			if (useTransform)
			{
				targetRaw[offset + position.offset] = transform.a * x + transform.c * y + transform.tx;
				targetRaw[offset + position.offset + 1] = transform.b * x + transform.d * y + transform.ty;
			}
			else
			{
				targetRaw[offset + position.offset] = x;
				targetRaw[offset + position.offset + 1] = y;
			}

			targetRaw[offset + texCoords.offset] = sourceRaw[sourceOffset + texCoords.offset];
			targetRaw[offset + texCoords.offset + 1] = sourceRaw[sourceOffset + texCoords.offset + 1];
			targetRaw[offset + color.offset] = sourceRaw[sourceOffset + color.offset];
			targetRaw[offset + color.offset + 1] = sourceRaw[sourceOffset + color.offset + 1];
			targetRaw[offset + color.offset + 2] = sourceRaw[sourceOffset + color.offset + 2];
			targetRaw[offset + color.offset + 3] = vertexAlpha;
			offset += stride;
		}
	}

	/** @return Stable batching key for the material type and texture source. */
	public function getBatchKey():String
	{
		return (_materialClass != null ? Type.getClassName(_materialClass) : "gx.rendering.Material")
			+ ":" + getVertexFormat().signature
			+ ":" + Std.string(getTextureIdentityFor(_texture));
	}

	private inline function get_vertexFormat():VertexDataFormat
	{
		return getVertexFormat();
	}

	private inline function get_texture():Texture
	{
		return _texture;
	}

	private function set_texture(value:Texture):Texture
	{
		if (_texture == value) return value;
		_texture = value;
		invalidateOwnerMaterial();
		return value;
	}

	private inline function get_textureRepeat():Bool
	{
		return samplerState.repeat;
	}

	private function set_textureRepeat(value:Bool):Bool
	{
		if (samplerState.repeat == value) return value;
		samplerState.repeat = value;
		invalidateOwnerMaterial();
		return value;
	}

	private inline function get_textureSmoothing():TextureSmoothing
	{
		return samplerState.smoothing;
	}

	private function set_textureSmoothing(value:TextureSmoothing):TextureSmoothing
	{
		var resolved = TextureSmoothing.resolve(value);
		if (samplerState.smoothing == resolved) return resolved;
		samplerState.smoothing = resolved;
		invalidateOwnerMaterial();
		return resolved;
	}

	@:dox(hide)
	public function __setOwnerMaterialInvalidation(callback:Void->Void):Void
	{
		_ownerMaterialInvalidation = callback;
	}

	@:dox(hide)
	public inline function invalidateOwnerMaterial():Void
	{
		if (_ownerMaterialInvalidation != null) _ownerMaterialInvalidation();
	}

	private static inline function writeQuadVertex(sourceRaw:Float32Array, sourceOffset:Int, target:Float32Array, targetOffset:Int, transform:Matrix, alpha:Float):Void
	{
		var x = sourceRaw[sourceOffset];
		var y = sourceRaw[sourceOffset + 1];
		var vertexAlpha = sourceRaw[sourceOffset + 7] * alpha;

		target[targetOffset] = transform.a * x + transform.c * y + transform.tx;
		target[targetOffset + 1] = transform.b * x + transform.d * y + transform.ty;
		target[targetOffset + 2] = sourceRaw[sourceOffset + 2];
		target[targetOffset + 3] = sourceRaw[sourceOffset + 3];
		target[targetOffset + 4] = sourceRaw[sourceOffset + 4] * vertexAlpha;
		target[targetOffset + 5] = sourceRaw[sourceOffset + 5] * vertexAlpha;
		target[targetOffset + 6] = sourceRaw[sourceOffset + 6] * vertexAlpha;
		target[targetOffset + 7] = vertexAlpha;
	}

	private static inline function getTextureIdentityFor(texture:Texture):Dynamic
	{
		return texture != null ? texture.data : null;
	}

	private inline function validateVertexDataFormat(source:VertexData):VertexDataFormat
	{
		var format = source != null ? source.format : null;
		var expected = getVertexFormat();
		if (format == null || !expected.matches(format))
		{
			throw new ArgumentError("VertexData format '" + (format != null ? format.signature : "null") + "' is incompatible with material format '" + expected.signature + "'.");
		}
		return expected;
	}

	private static inline function copyVertexFloats(source:Float32Array, sourceOffset:Int, target:Float32Array, targetOffset:Int, stride:Int):Void
	{
		for (index in 0...stride)
		{
			target[targetOffset + index] = source[sourceOffset + index];
		}
	}
}
