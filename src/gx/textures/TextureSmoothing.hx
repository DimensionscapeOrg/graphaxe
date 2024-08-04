package gx.textures;

/**
 * Texture filtering mode used by images, meshes, and text rendering.
 */
abstract TextureSmoothing(String) from String to String
{
	/** Point sampling with no smoothing. */
	public static inline final NONE:TextureSmoothing = "none";
	/** Bilinear filtering. */
	public static inline final BILINEAR:TextureSmoothing = "bilinear";
	/** Trilinear filtering with mip interpolation. */
	public static inline final TRILINEAR:TextureSmoothing = "trilinear";
	/** Global fallback smoothing used when callers pass an invalid value. */
	public static var defaultTextureSmoothing(default, set):TextureSmoothing = BILINEAR;

	/** @return `true` when the smoothing mode is one of the supported constants. */
	public static inline function isValid(value:TextureSmoothing):Bool
	{
		return value == NONE || value == BILINEAR || value == TRILINEAR;
	}

	/**
	 * Returns a valid smoothing mode, falling back to {@link defaultTextureSmoothing}.
	 *
	 * @param value Candidate smoothing mode.
	 * @return Resolved valid smoothing mode.
	 */
	public static inline function resolve(value:TextureSmoothing):TextureSmoothing
	{
		return isValid(value) ? value : defaultTextureSmoothing;
	}

	private static function set_defaultTextureSmoothing(value:TextureSmoothing):TextureSmoothing
	{
		defaultTextureSmoothing = isValid(value) ? value : BILINEAR;
		return defaultTextureSmoothing;
	}
}
