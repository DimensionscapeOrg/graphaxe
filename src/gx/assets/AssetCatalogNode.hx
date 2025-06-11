package gx.assets;

/**
 * Node in the generated logical asset tree.
 */
class AssetCatalogNode
{
	/** Child node paths in logical-path form. */
	public var children:Array<String> = [];
	/** Catalog entry id stored directly at this node, or `-1`. */
	public var entryId:Int = -1;
	/** Final path segment for this node. */
	public var name:String = "";
	/** Full logical path for this node. */
	public var path:String = "";

	/** Creates an empty catalog node. */
	public function new() {}
}
