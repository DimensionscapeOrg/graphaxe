package gx.text.events;

import gx.events.Event;
import gx.events.EventType;
import gx.text.events.LinkContextMenuEvent.LinkContextMenuItem;

/** Customize the editing menu without replacing text selection or editing behavior. */
class TextContextMenuEvent extends Event {
	public static inline var TEXT_CONTEXT_MENU:EventType<TextContextMenuEvent> = "textContextMenu";
	/** Character nearest the actual right-click, independent of an existing selection. */
	public var charIndex(default, null):Int;
	public var items:Array<LinkContextMenuItem>;
	public function new(charIndex:Int, items:Array<LinkContextMenuItem>) {
		super(TEXT_CONTEXT_MENU, true, null, true);
		this.charIndex = charIndex;
		this.items = items;
	}
}
