package gx.rendering;

import gx.textures.Texture;

/**
 * Programmable material that binds custom shader code, uniforms, and extra texture inputs.
 */
class ShaderMaterial extends Material
{
	/** Shader effect that supplies program source and cache identity. */
	public var effect(get, set):ShaderEffect;
	/** Vertex format supplied to the shader program. */
	public var customVertexFormat(get, set):VertexDataFormat;
	/** Additional named texture inputs used by the shader. */
	public var textureInputs(default, null):Array<ShaderTextureInput>;
	/** Named uniform values written into the shader. */
	public var uniforms(default, null):Array<ShaderUniform>;

	private var _effect:ShaderEffect;
	private var _customVertexFormat:VertexDataFormat;
	private var _premultipliedVertexColor:Bool = true;

	/**
	 * Creates a shader material.
	 *
	 * @param texture Optional primary texture.
	 * @param effect Optional shader effect descriptor.
	 */
	public function new(?texture:Texture, ?effect:ShaderEffect)
	{
		super(texture);
		_effect = effect != null ? effect : new ShaderEffect("gx.rendering.ShaderMaterial.default");
		_customVertexFormat = VertexDataFormat.STANDARD;
		uniforms = [];
		textureInputs = [];
	}

	/** @return Deep copy of the shader material. */
	public override function clone():Material
	{
		var clone = new ShaderMaterial(texture, _effect);
		clone.copyFrom(this);
		return clone;
	}

	/**
	 * Copies shader state from another material when it is also a shader material.
	 *
	 * @param other Source material.
	 */
	public override function copyFrom(other:Material):Void
	{
		var shaderMaterial:ShaderMaterial = other != null && other.isShaderMaterial() ? cast other : null;
		if (shaderMaterial != null)
		{
			_effect = shaderMaterial._effect;
			_customVertexFormat = shaderMaterial._customVertexFormat;
			_premultipliedVertexColor = shaderMaterial._premultipliedVertexColor;
			copyUniformsFrom(shaderMaterial.uniforms);
			copyTextureInputsFrom(shaderMaterial.textureInputs);
		}

		super.copyFrom(other);
	}

	/** @return `true` when both shader materials can share the same batch state. */
	public override function canShareBatchMaterialWith(other:Material):Bool
	{
		var shaderMaterial:ShaderMaterial = other != null && other.isShaderMaterial() ? cast other : null;
		return shaderMaterial != null
			&& super.canShareBatchMaterialWith(other)
			&& shaderMaterial._effect != null
			&& _effect != null
			&& shaderMaterial._effect.programKey == _effect.programKey
			&& uniformsMatch(shaderMaterial.uniforms)
			&& textureInputsMatch(shaderMaterial.textureInputs);
	}

	/** @return `true`, because shader materials can still batch when their state matches. */
	public override function supportsAutomaticTextureBatching():Bool
	{
		return true;
	}

	/** @return Number of auxiliary texture inputs reserved by the material. */
	public override function getReservedTextureSlotCount():Int
	{
		var count = 0;
		for (input in textureInputs)
		{
			if (input != null && input.texture != null) count++;
		}
		return count;
	}

	@:dox(hide)
	public override function drawsWhereVerticesAre():Bool
	{
		return hasExactMaterialClass(ShaderMaterial) && (_effect == null || _effect.getVertexSource() == null);
	}

	/** @return `true` for shader materials. */
	public override function isShaderMaterial():Bool
	{
		return true;
	}

	/** @return Vertex format used by this shader material. */
	public override function getVertexFormat():VertexDataFormat
	{
		return _customVertexFormat != null ? _customVertexFormat : VertexDataFormat.STANDARD;
	}

	/** @return Whether shader vertex colors are already premultiplied. */
	public override function usesPremultipliedVertexColor():Bool
	{
		return _premultipliedVertexColor;
	}

	/**
	 * Writes a 4x4 matrix uniform.
	 *
	 * @param name Uniform name.
	 * @param values Sixteen float values in matrix order.
	 * @return This shader material.
	 */
	public function setMatrix4(name:String, values:Array<Float>):ShaderMaterial
	{
		return setUniformValues(name, ShaderUniformType.MATRIX4, values);
	}

	/**
	 * Binds an auxiliary texture input.
	 *
	 * @param name Sampler name used in the shader.
	 * @param texture Texture to bind.
	 * @param pmaUniformName Optional uniform name that tracks premultiplied-alpha state.
	 * @return This shader material.
	 */
	public function setTextureInput(name:String, texture:Texture, ?pmaUniformName:String):ShaderMaterial
	{
		var input = getTextureInputByName(name);
		if (input == null)
		{
			textureInputs.push(new ShaderTextureInput(name, texture, pmaUniformName));
		}
		else
		{
			input.setTexture(texture);
			input.pmaUniformName = pmaUniformName;
		}

		invalidateOwnerMaterial();
		return this;
	}

	/**
	 * Writes a scalar float uniform.
	 *
	 * @param name Uniform name.
	 * @param x Scalar value.
	 * @return This shader material.
	 */
	public function setUniform1(name:String, x:Float):ShaderMaterial
	{
		var uniform = existingUniform(name, ShaderUniformType.FLOAT1, 1);
		if (uniform == null) return setUniformValues(name, ShaderUniformType.FLOAT1, [x]);
		var v = uniform.values;
		if (v[0] == x) return this;
		v[0] = x;
		invalidateOwnerMaterial();
		return this;
	}

	/**
	 * Writes a two-component float uniform.
	 *
	 * @param name Uniform name.
	 * @param x First component.
	 * @param y Second component.
	 * @return This shader material.
	 */
	public function setUniform2(name:String, x:Float, y:Float):ShaderMaterial
	{
		var uniform = existingUniform(name, ShaderUniformType.FLOAT2, 2);
		if (uniform == null) return setUniformValues(name, ShaderUniformType.FLOAT2, [x, y]);
		var v = uniform.values;
		if (v[0] == x && v[1] == y) return this;
		v[0] = x;
		v[1] = y;
		invalidateOwnerMaterial();
		return this;
	}

	/**
	 * Writes a four-component float uniform.
	 *
	 * @param name Uniform name.
	 * @param x First component.
	 * @param y Second component.
	 * @param z Third component.
	 * @param w Fourth component.
	 * @return This shader material.
	 */
	public function setUniform4(name:String, x:Float, y:Float, z:Float, w:Float):ShaderMaterial
	{
		var uniform = existingUniform(name, ShaderUniformType.FLOAT4, 4);
		if (uniform == null) return setUniformValues(name, ShaderUniformType.FLOAT4, [x, y, z, w]);
		var v = uniform.values;
		if (v[0] == x && v[1] == y && v[2] == z && v[3] == w) return this;
		v[0] = x;
		v[1] = y;
		v[2] = z;
		v[3] = w;
		invalidateOwnerMaterial();
		return this;
	}

	/**
	 * The uniform `name` when it already holds `count` values of `type`, so a per-frame setter can write them in place:
	 * no new arrays, and nothing invalidated when the value doesn't change. Values are compared and uploaded by
	 * value (ShaderUniform copies on construction), so writing in place is safe.
	 */
	private inline function existingUniform(name:String, type:ShaderUniformType, count:Int):ShaderUniform
	{
		var uniform = getUniformByName(name);
		return uniform != null && uniform.type == type && uniform.values != null && uniform.values.length == count ? uniform : null;
	}

	/**
	 * Removes an auxiliary texture input by name.
	 *
	 * @param name Sampler name to clear.
	 * @return This shader material.
	 */
	public function clearTextureInput(name:String):ShaderMaterial
	{
		removeTextureInputByName(name);
		invalidateOwnerMaterial();
		return this;
	}

	/**
	 * Removes a uniform by name.
	 *
	 * @param name Uniform name to clear.
	 * @return This shader material.
	 */
	public function clearUniform(name:String):ShaderMaterial
	{
		removeUniformByName(name);
		invalidateOwnerMaterial();
		return this;
	}

	private function get_effect():ShaderEffect
	{
		return _effect;
	}

	private function set_effect(value:ShaderEffect):ShaderEffect
	{
		if (value == null) value = new ShaderEffect("gx.rendering.ShaderMaterial.default");
		if (_effect == value) return value;
		_effect = value;
		invalidateOwnerMaterial();
		return value;
	}

	private inline function get_customVertexFormat():VertexDataFormat
	{
		return getVertexFormat();
	}

	private function set_customVertexFormat(value:VertexDataFormat):VertexDataFormat
	{
		var resolved = value != null ? value : VertexDataFormat.STANDARD;
		if (_customVertexFormat != null && _customVertexFormat.matches(resolved)) return resolved;
		_customVertexFormat = resolved;
		invalidateOwnerMaterial();
		return resolved;
	}

	public function setPremultipliedVertexColor(value:Bool):ShaderMaterial
	{
		if (_premultipliedVertexColor == value) return this;
		_premultipliedVertexColor = value;
		invalidateOwnerMaterial();
		return this;
	}

	private function setUniformValues(name:String, type:ShaderUniformType, values:Array<Float>):ShaderMaterial
	{
		var uniform = getUniformByName(name);
		if (uniform == null)
		{
			uniforms.push(new ShaderUniform(name, type, values));
		}
		else
		{
			uniform.type = type;
			uniform.values = values != null ? values.copy() : [];
		}

		invalidateOwnerMaterial();
		return this;
	}

	private function getUniformByName(name:String):ShaderUniform
	{
		for (uniform in uniforms)
		{
			if (uniform != null && uniform.name == name) return uniform;
		}

		return null;
	}

	private function getTextureInputByName(name:String):ShaderTextureInput
	{
		for (input in textureInputs)
		{
			if (input != null && input.name == name) return input;
		}

		return null;
	}

	private function copyUniformsFrom(source:Array<ShaderUniform>):Void
	{
		uniforms.resize(0);
		if (source == null) return;

		for (uniform in source)
		{
			if (uniform != null) uniforms.push(uniform.clone());
		}
	}

	private function copyTextureInputsFrom(source:Array<ShaderTextureInput>):Void
	{
		textureInputs.resize(0);
		if (source == null) return;

		for (input in source)
		{
			if (input != null) textureInputs.push(input.clone());
		}
	}

	private function uniformsMatch(other:Array<ShaderUniform>):Bool
	{
		if (uniforms.length != (other != null ? other.length : 0)) return false;

		for (index in 0...uniforms.length)
		{
			var current = uniforms[index];
			var candidate = other[index];
			if (current == null)
			{
				if (candidate != null) return false;
			}
			else if (!current.matches(candidate))
			{
				return false;
			}
		}

		return true;
	}

	private function textureInputsMatch(other:Array<ShaderTextureInput>):Bool
	{
		if (textureInputs.length != (other != null ? other.length : 0)) return false;

		for (index in 0...textureInputs.length)
		{
			var current = textureInputs[index];
			var candidate = other[index];
			if (current == null)
			{
				if (candidate != null) return false;
			}
			else if (!current.matches(candidate))
			{
				return false;
			}
		}

		return true;
	}

	private function removeUniformByName(name:String):Void
	{
		for (index in 0...uniforms.length)
		{
			if (uniforms[index] != null && uniforms[index].name == name)
			{
				uniforms.splice(index, 1);
				return;
			}
		}
	}

	private function removeTextureInputByName(name:String):Void
	{
		for (index in 0...textureInputs.length)
		{
			if (textureInputs[index] != null && textureInputs[index].name == name)
			{
				textureInputs.splice(index, 1);
				return;
			}
		}
	}

}
