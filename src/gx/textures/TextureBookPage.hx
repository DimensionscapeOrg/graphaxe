package gx.textures;

/**
 * Registered whole-texture page inside a {@link TextureBook}.
 *
 * Every book page publishes exactly one addressable entry that resolves to the same root texture.
 */
class TextureBookPage
{
	/** Whether this page is still attached to a live book. */
	public var active(default, null):Bool = true;
	/** Book that currently owns this page, or `null` after removal. */
	public var book(default, null):TextureBook;
	/** Entry published by this page, or `null` after removal. */
	public var entry(default, null):TextureBookEntry;
	/** Stable page id used for dictionary-style lookup. */
	public var id(default, null):String;
	/** Dense zero-based page index assigned by the book, or `-1` after removal. */
	public var index(default, null):Int = -1;
	/** Texture-array family this page is in, or `null` when arrays are not active. */
	public var family(default, null):TextureArrayFamily;
	/** Texture-array layer assigned to this page, or `-1` when arrays are not active. */
	public var layer(default, null):Int = -1;
	/** Whether the book owns the lifetime of the page texture. */
	public var ownsAsset(default, null):Bool;
	/** Root texture for the page. */
	public var texture(default, null):Texture;

	/** Stable id of the entry published by this page, or `null` when detached. */
	public var entryId(get, never):String;

	@:allow(gx.textures.TextureBook)
	private function new(book:TextureBook, id:String, texture:Texture, layer:Int = -1, ownsAsset:Bool = false, ?family:TextureArrayFamily)
	{
		this.family = family;
		this.book = book;
		this.id = id;
		this.texture = texture;
		this.layer = layer;
		this.ownsAsset = ownsAsset;
	}

	private function get_entryId():String
	{
		return entry != null ? entry.id : null;
	}

	/** Returns the root page texture while the page remains active. */
	public function getTexture():Texture
	{
		return active ? texture : null;
	}

	@:allow(gx.textures.TextureBook)
	private function __attachEntry(entry:TextureBookEntry):Void
	{
		this.entry = entry;
	}

	@:allow(gx.textures.TextureBook)
	private function __detach():Void
	{
		active = false;
		index = -1;
		book = null;
		entry = null;
		texture = null;
		family = null;
		layer = -1;
	}

	@:allow(gx.textures.TextureBook)
	private function __setTexture(value:Texture):Void
	{
		texture = value;
	}

	@:allow(gx.textures.TextureBook)
	private function __setIndex(value:Int):Void
	{
		index = value;
	}
}
