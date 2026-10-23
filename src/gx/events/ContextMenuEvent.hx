package gx.events;

import gx.display.DisplayObject;

/** Menu-opening event is cancelable; item-selection events identify the clicked object and menu owner. */
class ContextMenuEvent extends Event {
	public static inline var MENU_SELECT:EventType<ContextMenuEvent> = "menuSelect";
	public static inline var MENU_ITEM_SELECT:EventType<ContextMenuEvent> = "menuItemSelect";
	public var mouseTarget:DisplayObject;
	public var contextMenuOwner:DisplayObject;
	public function new(type:String, bubbles = false, cancelable = false, ?mouseTarget:DisplayObject, ?contextMenuOwner:DisplayObject) {
		super(type, bubbles, null, cancelable);
		this.mouseTarget = mouseTarget;
		this.contextMenuOwner = contextMenuOwner;
	}
}
