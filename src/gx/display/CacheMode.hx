package gx.display;

/**
 * Source-caching modes supported by {@link DisplayObjectContainer}.
 */
enum abstract CacheMode(String) from String to String
{
	/** Disables source caching. */
	var NONE = "none";

	/** Caches the container subtree into an offscreen texture. */
	var SOURCE = "source";

	/**
	 * Checks whether a cache mode value is part of the supported Graphaxe set.
	 *
	 * @param value Cache mode to validate.
	 * @return `true` when the mode is supported.
	 */
	public static inline function isValid(value:CacheMode):Bool
	{
		return value == NONE || value == SOURCE;
	}
}
