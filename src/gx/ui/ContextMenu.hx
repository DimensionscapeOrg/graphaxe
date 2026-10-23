package gx.ui;

import gx.display.DisplayObject;
import gx.events.ContextMenuEvent;
import gx.events.EventDispatcher;
import gx.text.events.LinkContextMenuEvent.LinkContextMenuItem;
import gx.text._internal.ui.LinkContextMenu;

/** Shared context menu for display objects, text and documents. Native popup where supported, GraphAxe overlay otherwise. */
class ContextMenu extends EventDispatcher {
	public var customItems:Array<ContextMenuItem> = [];
	public var clipboardItems = new ContextMenuClipboardItems();
	public var clipboardMenu = true;
	var builtInsVisible = true;
	var presenter:LinkContextMenu;
	var target:DisplayObject;
	var removed:gx.events.Event->Void;
	static var current:ContextMenu;
	public static var isShowing(get, never):Bool;
	static function get_isShowing():Bool return current != null;
	public function new() { super(); }
	/** Hides automatic text/link actions; custom entries are unaffected. */
	public function hideBuiltInItems():Void { builtInsVisible = false; }
	/** Copies item values and configuration; listeners are not copied. */
	public function clone():ContextMenu {
		var result = new ContextMenu();
		result.clipboardItems = clipboardItems.clone(); result.clipboardMenu = clipboardMenu;
		result.builtInsVisible = builtInsVisible;
		result.customItems = [for (item in customItems) if (item != null) item.clone()];
		return result;
	}
	/** Resolves the nearest attached menu. Disabling menus on any ancestor suppresses the subtree's menu. */
	public static function showFor(target:DisplayObject, x:Float, y:Float, defaults:Array<LinkContextMenuItem>, valid:()->Bool, ?presenter:LinkContextMenu):Bool {
		var owner = target, attached:DisplayObject = null;
		while (owner != null) {
			if (!owner.contextMenuEnabled) return false;
			if (attached == null && owner.contextMenu != null) attached = owner;
			owner = owner.parent;
		}
		if (target.stage == null || !valid()) return false;
		if (attached == null && (defaults == null || defaults.length == 0)) return false;
		if (current != null) current.hide();
		var menu = attached == null ? new ContextMenu() : attached.contextMenu;
		owner = attached == null ? target : attached;
		var event = new ContextMenuEvent(ContextMenuEvent.MENU_SELECT, false, true, target, owner);
		menu.dispatchEvent(event);
		if (event.defaultPrevented || !valid() || target.stage == null) return false;
		var actions:Array<LinkContextMenuItem> = [];
		if (menu.builtInsVisible && defaults != null) for (item in defaults) {
			var allowed = switch item.id {
				case "copy": menu.clipboardMenu && menu.clipboardItems.copy;
				case "cut": menu.clipboardMenu && menu.clipboardItems.cut;
				case "paste": menu.clipboardMenu && menu.clipboardItems.paste;
				case "delete": menu.clipboardMenu && menu.clipboardItems.delete;
				case "selectAll": menu.clipboardMenu && menu.clipboardItems.selectAll;
				default: true;
			};
			if (allowed) actions.push(item);
		}
		for (item in menu.customItems.copy()) if (item != null && item.visible) {
			var captured = item;
			var action = new LinkContextMenuItem("custom:" + actions.length, item.caption, () -> {
				if (captured.enabled && captured.visible) captured.dispatchEvent(new ContextMenuEvent(ContextMenuEvent.MENU_ITEM_SELECT, false, false, target, owner));
			});
			action.enabled = item.enabled; action.separatorBefore = item.separatorBefore;
			actions.push(action);
		}
		if (actions.length == 0) return false;
		current = menu;
		menu.target = target;
		menu.removed = _ -> menu.hide();
		target.addEventListener(gx.events.Event.REMOVED_FROM_STAGE, menu.removed);
		if (presenter != null) menu.presenter = presenter;
		if (menu.presenter == null) menu.presenter = new LinkContextMenu();
		var originalStage = target.stage;
		menu.presenter.show(originalStage, x, y, actions, () -> {
			if (target.stage != originalStage || !valid()) return false;
			if (attached != null && (attached.contextMenu != menu || ownerFor(target) != attached)) return false;
			var p = target;
			while (p != null) { if (!p.visible || !p.contextMenuEnabled) return false; p = p.parent; }
			return true;
		});
		if (menu.presenter.overlay == null) menu.releaseOwner(); // Native popup returns after dismissal.
		else menu.presenter.overlay.addEventListener(gx.events.Event.CLOSE, _ -> menu.releaseOwner());
		return true;
	}
	public static function enabledFor(target:DisplayObject):Bool {
		while (target != null) { if (!target.contextMenuEnabled) return false; target = target.parent; }
		return true;
	}
	public static function ownerFor(target:DisplayObject):DisplayObject {
		while (target != null) { if (target.contextMenu != null) return target; target = target.parent; }
		return null;
	}
	public function hide():Void {
		if (presenter != null) presenter.hide();
		releaseOwner();
	}
	function releaseOwner():Void {
		if (target != null && removed != null) target.removeEventListener(gx.events.Event.REMOVED_FROM_STAGE, removed);
		target = null; removed = null;
		if (current == this) current = null;
	}
	/** Dismiss only a popup belonging to this display subtree. */
	public static function dismissFor(owner:DisplayObject):Void {
		if (current == null) return;
		var p = current.target;
		while (p != null) { if (p == owner) { current.hide(); return; } p = p.parent; }
	}
	/** Close the popup when its owner leaves the stage. */
	public static function dismiss():Void { if (current != null) current.hide(); }
}
