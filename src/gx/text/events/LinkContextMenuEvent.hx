package gx.text.events;

import gx.events.Event;
import gx.events.EventType;

/** Bubbling opportunity to customize a text link's menu before it is displayed.
 * Clear or replace items, append application actions, or preventDefault to handle it yourself.
 */
class LinkContextMenuEvent extends Event {
	public static inline var LINK_CONTEXT_MENU:EventType<LinkContextMenuEvent> = "linkContextMenu";
	public var url(default, null):String;
	public var linkText(default, null):String;
	public var items:Array<LinkContextMenuItem>;
	public function new(url:String, linkText:String, items:Array<LinkContextMenuItem>) {
		super(LINK_CONTEXT_MENU, true, null, true);
		this.url = url; this.linkText = linkText; this.items = items;
	}
}

/** Application callback, never a command interpreted from a URL or label. */
class LinkContextMenuItem {
	public var id:String;
	public var label:String;
	public var enabled:Bool = true;
	public var separatorBefore:Bool = false;
	public var run:Void->Void;
	public function new(id:String, label:String, run:Void->Void) { this.id = id; this.label = label; this.run = run; }
}
