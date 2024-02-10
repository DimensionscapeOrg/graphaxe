package gx.events;

import gx.textures.TextureBook;
import gx.textures.TextureBookEntry;
import gx.textures.TextureBookPage;
import gx.textures.TextureResourceChangeType;

/**
 * Change event dispatched by {@link TextureBook}.
 */
class TextureBookEvent extends Event
{
	/** Canonical change event type for texture-book mutations. */
	public static inline var CHANGE:EventType<TextureBookEvent> = cast Event.CHANGE;

	public var book(default, null):TextureBook;
	public var changeType(default, null):TextureResourceChangeType;
	public var entry(default, null):TextureBookEntry;
	public var entryId(get, never):String;
	public var page(default, null):TextureBookPage;
	public var pageId(get, never):String;

	public function new(book:TextureBook, changeType:TextureResourceChangeType, ?page:TextureBookPage, ?entry:TextureBookEntry, type:String = CHANGE)
	{
		super(type);
		this.book = book;
		this.changeType = changeType;
		this.page = page;
		this.entry = entry;
	}

	private function get_entryId():String
	{
		return entry != null ? entry.id : null;
	}

	private function get_pageId():String
	{
		return page != null ? page.id : null;
	}
}
