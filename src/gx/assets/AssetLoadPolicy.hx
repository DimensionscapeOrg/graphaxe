package gx.assets;

/**
 * Load policy override passed to {@link AssetManager.load}.
 */
abstract AssetLoadPolicy(String) from String to String
{
	/** Force a fresh load instead of reusing any cached resident value. */
	public static inline final BYPASS_CACHE:AssetLoadPolicy = "bypassCache";
	/** Use the asset manager's normal caching behavior. */
	public static inline final DEFAULT:AssetLoadPolicy = "default";
}
