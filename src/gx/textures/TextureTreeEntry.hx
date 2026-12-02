package gx.textures;

/**
 * Stable logical asset entry tracked by an {@link TextureTree}.
 *
 * Entries are the public lookup handles returned by the tree. Their identity and numeric index
 * stay stable until the entry is removed, while the resolved texture and page metadata can change
 * as managed atlas pages are rebuilt.
 */
class TextureTreeEntry
{
	/** Whether this entry still resolves to a live texture inside its owning tree. */
	public var available(default, null):Bool = true;
	/** Tree that currently owns this entry, or `null` after removal. */
	public var tree(default, null):TextureTree;
	/** Stable dictionary-style id used to retrieve the entry from the tree. */
	public var id(default, null):String;
	/** Dense zero-based index assigned by the tree, or `-1` after removal. */
	public var index(get, never):Int;
	@:allow(gx.textures.TextureTree)
	private var __index:Int = -1;
	/** Whether this entry comes from the tree's managed runtime atlas rather than a fixed page. */
	public var managed(default, null):Bool;
	/** Page that currently backs this entry. */
	public var page(default, null):TextureTreePage;
	/** Monotonic revision that increments when the entry resolves to a different texture or page. */
	public var revision(default, null):Int = 0;
	/** Optional source-region name when the entry comes from an atlas page. */
	public var sourceName(default, null):String;
	/** Texture currently resolved for this entry. */
	public var texture(default, null):Texture;
	/** Number of live placement leases. Retained entries cannot be evicted or moved. */
	public var retainCount(default, null):Int = 0;

	@:allow(gx.textures.TextureTree)
	private function __retain():Void
	{
		retainCount++;
		if (tree != null) tree.__onEntryRetained(this);
	}
	@:allow(gx.textures.TextureTreeLease)
	private function __release():Void
	{
		if (retainCount == 0) return;
		retainCount--;
		if (tree != null) tree.__onEntryReleased();
	}

	/** Id of the page that currently backs this entry, or `null` when unavailable. */
	public var pageId(get, never):String;

	/**
	 * Creates a new texture-tree entry.
	 *
	 * Higher-level code normally receives entries from {@link TextureTree} rather than constructing
	 * them directly.
	 */
	@:allow(gx.textures.TextureTree)
	private function new(tree:TextureTree, id:String, texture:Texture, page:TextureTreePage, sourceName:String, managed:Bool)
	{
		this.tree = tree;
		this.id = id;
		this.texture = texture;
		this.page = page;
		this.sourceName = sourceName;
		this.managed = managed;
	}

	private function get_index():Int
	{
		if (tree != null) tree.settleIndices();
		return __index;
	}

	private function get_pageId():String
	{
		return page != null ? page.id : null;
	}

	@:allow(gx.textures.TextureTree)
	private function __detach():Void
	{
		available = false;
		__index = -1;
		tree = null;
		page = null;
		texture = null;
	}

	@:allow(gx.textures.TextureTree)
	private function __setIndex(value:Int):Void
	{
		__index = value;
	}

	@:allow(gx.textures.TextureTree)
	private function __setResolved(texture:Texture, page:TextureTreePage, sourceName:String):Void
	{
		this.texture = texture;
		this.page = page;
		this.sourceName = sourceName;
		this.available = texture != null;
		revision++;
	}
}
