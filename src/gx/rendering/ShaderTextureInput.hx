package gx.rendering;

import gx.textures.Texture;

/**
 * Named auxiliary texture binding used by {@link ShaderMaterial}.
 */
class ShaderTextureInput
{
	/** Sampler name used in the shader. */
	public var name(default, null):String;
	/** Optional Boolean or float uniform name that tracks premultiplied-alpha state. */
	public var pmaUniformName:Null<String>;
	/** Texture bound to the sampler. */
	public var texture:Texture;

	/**
	 * Creates a named shader texture input.
	 *
	 * @param name Sampler name used in the shader.
	 * @param texture Bound texture.
	 * @param pmaUniformName Optional uniform name that tracks premultiplied-alpha state.
	 */
	public function new(name:String, texture:Texture, ?pmaUniformName:String)
	{
		this.name = name;
		this.texture = texture;
		this.pmaUniformName = pmaUniformName;
	}

	/** @return Deep copy of the texture input descriptor. */
	public function clone():ShaderTextureInput
	{
		return new ShaderTextureInput(name, texture, pmaUniformName);
	}

	/** @return `true` when two texture inputs are equivalent for batching. */
	public function matches(other:ShaderTextureInput):Bool
	{
		var thisIdentity = texture != null ? texture.data : null;
		var otherIdentity = other != null && other.texture != null ? other.texture.data : null;
		return other != null
			&& other.name == name
			&& other.pmaUniformName == pmaUniformName
			&& thisIdentity == otherIdentity;
	}

	/**
	 * Rebinds the input to a new texture.
	 *
	 * @param value Texture to bind.
	 * @return This input descriptor.
	 */
	public function setTexture(value:Texture):ShaderTextureInput
	{
		texture = value;
		return this;
	}
}
