package gx.assets;

/**
 * Bundle entry from a generated asset catalog.
 */
class AssetCatalogBundle
{
	/** Catalog entry ids included in the bundle. */
	public var entryIds:Array<Int> = [];
	/** Bundle id used by {@link AssetBundleRef}. */
	public var id:Int = -1;
	/** Bundle name used by generated typed accessors. */
	public var name:String = "";

	/** Creates an empty bundle record. */
	public function new() {}
}
