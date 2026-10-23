package gx.ui;

import gx.events.EventDispatcher;

/** AIR-style menu entry. Listen for ContextMenuEvent.MENU_ITEM_SELECT to handle activation. */
class ContextMenuItem extends EventDispatcher {
	public var caption:String;
	public var separatorBefore:Bool;
	public var enabled:Bool;
	public var visible:Bool;
	/** Optional application identifier; captions need not be unique. */
	public var id:String;
	public function new(caption:String, separatorBefore = false, enabled = true, visible = true) {
		super();
		this.caption = caption;
		this.separatorBefore = separatorBefore;
		this.enabled = enabled;
		this.visible = visible;
	}
	/** Copies values, not event listeners. */
	public function clone():ContextMenuItem {
		var result = new ContextMenuItem(caption, separatorBefore, enabled, visible);
		result.id = id;
		return result;
	}
}
