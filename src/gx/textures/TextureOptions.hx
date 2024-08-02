package gx.textures;

/**
 * Immutable-style options bag used when creating textures and texture data.
 */
class TextureOptions
{
	/** Whether non-power-of-two textures should be promoted to power-of-two allocations. */
	public var forcePotTexture:Bool;
	/** Whether mip maps should be generated or expected. */
	public var mipMapping:Bool;
	/** Whether the texture should favor render-target style usage. */
	public var optimizeForRenderToTexture:Bool;
	/** Whether the texture uses premultiplied alpha. */
	public var premultipliedAlpha:Bool;
	/** Whether the texture should repeat in UV space. */
	public var repeat:Bool;
	/** Logical content scale factor. */
	public var scale:Float;

	/**
	 * Creates texture options.
	 *
	 * @param scale Logical content scale factor.
	 * @param mipMapping Whether mip maps should be used.
	 * @param premultipliedAlpha Whether the texture uses premultiplied alpha.
	 * @param forcePotTexture Whether non-power-of-two textures should be promoted.
	 * @param repeat Whether the texture should repeat in UV space.
	 * @param optimizeForRenderToTexture Whether the texture should favor render-target usage.
	 */
	public function new(scale:Float = 1.0, mipMapping:Bool = false, premultipliedAlpha:Bool = true, forcePotTexture:Bool = false, repeat:Bool = false,
			optimizeForRenderToTexture:Bool = false)
	{
		this.scale = scale > 0.0 ? scale : 1.0;
		this.mipMapping = mipMapping;
		this.premultipliedAlpha = premultipliedAlpha;
		this.forcePotTexture = forcePotTexture;
		this.repeat = repeat;
		this.optimizeForRenderToTexture = optimizeForRenderToTexture;
	}

	/** @return Deep copy of the options bag. */
	public function clone():TextureOptions
	{
		return new TextureOptions(scale, mipMapping, premultipliedAlpha, forcePotTexture, repeat, optimizeForRenderToTexture);
	}

	/**
	 * Copies fields from another options bag.
	 *
	 * @param other Source options.
	 */
	public function copyFrom(other:TextureOptions):Void
	{
		scale = other.scale;
		mipMapping = other.mipMapping;
		premultipliedAlpha = other.premultipliedAlpha;
		forcePotTexture = other.forcePotTexture;
		repeat = other.repeat;
		optimizeForRenderToTexture = other.optimizeForRenderToTexture;
	}
}
