package gx.textures;

/**
 * Stable logical entry published by a {@link TextureBook}.
 *
 * Entries expose one whole texture and always resolve through exactly one page.
 */
class TextureBookEntry
{
	/** Whether this entry still resolves to a live texture inside its owning book. */
	public var available(default, null):Bool = true;
	/** Book that currently owns this entry, or `null` after removal. */
	public var book(default, null):TextureBook;
	/** Stable dictionary-style id used to retrieve the entry from the book. */
	public var id(default, null):String;
	/** Dense zero-based index assigned by the book, or `-1` after removal. */
	public var index(default, null):Int = -1;
	/** Page that currently backs this entry. */
	public var page(default, null):TextureBookPage;
	/** Monotonic revision that increments when the entry is rebound. */
	public var revision(default, null):Int = 0;
	/** Texture currently resolved for this entry. */
	public var texture(default, null):Texture;

	/** Id of the page that currently backs this entry, or `null` when unavailable. */
	public var pageId(get, never):String;

	@:allow(gx.textures.TextureBook)
	private function new(book:TextureBook, id:String, texture:Texture, page:TextureBookPage)
	{
		this.book = book;
		this.id = id;
		this.texture = texture;
		this.page = page;
	}

	private function get_pageId():String
	{
		return page != null ? page.id : null;
	}

	@:allow(gx.textures.TextureBook)
	private function __detach():Void
	{
		available = false;
		index = -1;
		book = null;
		page = null;
		texture = null;
	}

	@:allow(gx.textures.TextureBook)
	private function __setIndex(value:Int):Void
	{
		index = value;
	}

	@:allow(gx.textures.TextureBook)
	private function __setTexture(value:Texture):Void
	{
		texture = value;
		revision++;
	}

	@:allow(gx.textures.TextureBook)
	private function __setResolved(texture:Texture, page:TextureBookPage):Void
	{
		this.texture = texture;
		this.page = page;
		this.available = texture != null;
		revision++;
	}
}
