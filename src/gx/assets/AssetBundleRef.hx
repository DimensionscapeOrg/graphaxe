package gx.assets;

/**
 * Handle to an asset bundle in an {@link AssetCatalog}.
 */
abstract AssetBundleRef(Int) from Int to Int
{
	/** Raw bundle id. */
	public var id(get, never):Int;

	/**
	 * Creates a new bundle reference.
	 *
	 * @param id Bundle id.
	 */
	public inline function new(id:Int)
	{
		this = id;
	}

	/** Returns `true` when this reference points at a valid bundle id. */
	public inline function isValid():Bool
	{
		return this >= 0;
	}

	private inline function get_id():Int
	{
		return this;
	}
}
