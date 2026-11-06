package gx.assets;

/**
 * Cache residency hint attached to generated catalog entries.
 */
abstract AssetCacheHint(String) from String to String
{
	/** Let the asset manager choose an appropriate strategy. */
	public static inline final AUTO:AssetCacheHint = "auto";
	/** Prefer keeping the asset resident once loaded. */
	public static inline final PERSIST:AssetCacheHint = "persist";
	/** Prefer evictable, short-lived caching. */
	public static inline final TRANSIENT:AssetCacheHint = "transient";
	/**
	 * Sounds: load for streamed playback (`AudioEngine.stream`) rather than decoding the whole file, for music and other
	 * long tracks. Preparing a bundle then only opens them. Other kinds load as `AUTO`.
	 */
	public static inline final STREAM:AssetCacheHint = "stream";
}
