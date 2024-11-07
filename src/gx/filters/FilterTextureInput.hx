package gx.filters;

import gx.textures.Texture;

/**
 * Named texture input bound to a custom fragment filter shader.
 */
class FilterTextureInput
{
	/** Sampler uniform name in the shader. */
	public var name(default, null):String;
	/** Optional PMA uniform paired with the sampler. */
	public var pmaUniformName(default, null):Null<String>;
	/** Texture bound to the sampler. */
	public var texture(default, null):Texture;

	/**
	 * Creates a filter texture input binding.
	 */
	public function new(name:String, texture:Texture, ?pmaUniformName:String)
	{
		this.name = name;
		this.texture = texture;
		this.pmaUniformName = pmaUniformName;
	}

	/** Replaces the bound texture and returns `this` for chaining. */
	public function setTexture(value:Texture):FilterTextureInput
	{
		texture = value;
		return this;
	}
}
