package gx.assets;

/**
 * Typed handle to an entry in an {@link AssetCatalog}.
 */
abstract AssetRef<T>(Int) from Int to Int
{
	/** Raw catalog entry id. */
	public var id(get, never):Int;

	/**
	 * Creates a new typed asset reference.
	 *
	 * @param id Catalog entry id.
	 */
	public inline function new(id:Int)
	{
		this = id;
	}

	/** Returns `true` when this reference points at a valid catalog entry id. */
	public inline function isValid():Bool
	{
		return this >= 0;
	}

	private inline function get_id():Int
	{
		return this;
	}
}
