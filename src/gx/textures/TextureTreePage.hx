package gx.textures;

/**
 * Registered page inside an {@link TextureTree}.
 *
 * A page may wrap a fixed compile-time atlas, a whole-page texture, or a managed runtime atlas
 * page. Consumers typically inspect pages to enumerate atlas regions or to obtain the root page
 * texture for systems like `Tileset`.
 */
class TextureTreePage
{
	private var backingPage:TextureBookPage;

	/** Whether this page is still attached to a live tree. */
	public var active(default, null):Bool = true;
	/** Atlas view published by this page when it was registered from a `TextureAtlas`. */
	public var atlas(default, null):TextureAtlas;
	/** Id of the backing `TextureBook` when this page belongs to one, or `null` for local exception pages. */
	public var bookId(default, null):String;
	/** Tree that currently owns this page, or `null` after removal. */
	public var tree(default, null):TextureTree;
	/** Number of registered entries that currently resolve through this page. */
	public var entryCount(default, null):Int = 0;
	/** Stable page id used for dictionary-style lookup. */
	public var id(default, null):String;
	/** Dense zero-based page index assigned by the tree, or `-1` after removal. */
	public var index(default, null):Int = -1;
	/** Texture-array layer assigned to this page, or `-1` when the backing book is not using arrays. */
	public var layer(default, null):Int = -1;
	/** Whether this page belongs to the tree's managed runtime atlas. */
	public var managed(default, null):Bool;
	/** Whether the tree owns the lifetime of the page asset. */
	public var ownsAsset(default, null):Bool;
	/** Root texture for the page. */
	public var texture(default, null):Texture;

	/**
	 * Creates a new texture-tree page descriptor.
	 *
	 * Higher-level code normally receives pages from {@link TextureTree} rather than constructing them
	 * directly.
	 */
	@:allow(gx.textures.TextureTree)
	private function new(tree:TextureTree, id:String, texture:Texture, ?atlas:TextureAtlas, layer:Int = -1, managed:Bool = false, ownsAsset:Bool = false)
	{
		this.tree = tree;
		this.id = id;
		this.texture = texture;
		this.atlas = atlas;
		this.layer = layer;
		this.managed = managed;
		this.ownsAsset = ownsAsset;
	}

	/** Returns atlas region names published by this page, optionally filtered by prefix. */
	public function getNames(prefix:String = ""):Array<String>
	{
		return atlas != null ? atlas.getNames(prefix) : [];
	}

	/**
	 * Resolves a texture from this page.
	 *
	 * Pass `null` to retrieve the root page texture, or a region name to look up an atlas entry.
	 */
	public function getTexture(name:String = null):Texture
	{
		if (!active) return null;
		if (name == null || name.length == 0) return texture;
		return atlas != null ? atlas.getTexture(name) : null;
	}

	/** Returns all atlas-region textures published by this page, optionally filtered by prefix. */
	public function getTextures(prefix:String = ""):Array<Texture>
	{
		if (!active) return [];
		return atlas != null ? atlas.getTextures(prefix) : [];
	}

	@:allow(gx.textures.TextureTree)
	private function __attachBackingPage(page:TextureBookPage):Void
	{
		backingPage = page;
		if (page != null)
		{
			texture = page.texture;
			layer = page.layer;
		}
	}

	@:allow(gx.textures.TextureTree)
	private function __detach():Void
	{
		active = false;
		index = -1;
		entryCount = 0;
		backingPage = null;
		bookId = null;
		tree = null;
		texture = null;
		atlas = null;
		layer = -1;
	}

	@:allow(gx.textures.TextureTree)
	private function __hasBackingPage():Bool
	{
		return backingPage != null;
	}

	@:allow(gx.textures.TextureTree)
	private function __getBackingBook():TextureBook
	{
		return backingPage != null ? backingPage.book : null;
	}

	@:allow(gx.textures.TextureTree)
	private function __setBookId(value:String):Void
	{
		bookId = value;
	}

	@:allow(gx.textures.TextureTree)
	private function __setEntryCount(value:Int):Void
	{
		entryCount = value;
	}

	@:allow(gx.textures.TextureTree)
	private function __setIndex(value:Int):Void
	{
		index = value;
	}
}
