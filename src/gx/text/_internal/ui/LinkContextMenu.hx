package gx.text._internal.ui;

import gx.display.Stage;
import gx.events.Event;
import gx.system.Clipboard;
import gx.text.RichTextFormat;
import gx.text._internal.ui.TextContextMenuOverlay.TextContextMenuAction;
import lime.ui.Menu;
import lime.ui.MenuItem;
import gx.text.events.LinkContextMenuEvent;
import gx.text.events.LinkContextMenuEvent.LinkContextMenuItem;
import gx.display.DisplayObject;

/** Shared link menu for rich textfields and virtualized documents. */
class LinkContextMenu {
	@:allow(gx.ui.ContextMenu)
	var overlay:TextContextMenuOverlay;
	public function new() {}
	public static function actions(format:RichTextFormat, text:String, open:Void->Void, ?copy:String->Void):Array<LinkContextMenuItem> {
		var url = format.url;
		var internal = StringTools.startsWith(url, "event:");
		var copyText = copy == null ? (value:String) -> Clipboard.text = value : copy;
		return [new LinkContextMenuItem("open", internal ? "Open" : "Open Link", open),
			new LinkContextMenuItem("copyLink", internal ? "Copy Link Text" : "Copy Link Address", () -> copyText(internal ? text : url))];
	}
	public function showLink(owner:DisplayObject, x:Float, y:Float, format:RichTextFormat, text:String, open:Void->Void, valid:Void->Bool):Void {
		var event = new LinkContextMenuEvent(format.url, text, actions(format, text, open));
		owner.dispatchEvent(event);
		if (!event.defaultPrevented && valid()) gx.ui.ContextMenu.showFor(owner, x, y, event.items, valid, this);
	}
	public function show(stage:Stage, x:Float, y:Float, actions:Array<LinkContextMenuItem>, valid:Void->Bool):Void {
		hide();
		if (stage == null || actions == null || actions.length == 0) return;
		if (Menu.isSupported && stage.window != null) {
			var menu = new Menu();
			for (action in actions) {
				if (action.separatorBefore) menu.addSeparator();
				var item = menu.addItem(new MenuItem(action.label));
				item.enabled = action.enabled;
				item.onSelect.add(() -> { if (valid() && action.enabled) action.run(); });
			}
			// RIGHT_CLICK is dispatched after button release; native popup owns its input loop.
			var window = stage.window.nativeWindow;
			menu.popup(window, x * window.width / stage.stageWidth, y * window.height / stage.stageHeight);
			return;
		}
		overlay = new TextContextMenuOverlay();
		overlay.addEventListener(TextContextMenuOverlay.ACTION, (event:Event) -> {
			if (valid()) for (action in actions) if (action.id == event.data && action.enabled) { action.run(); break; }
		});
		overlay.show(stage, x, y, [for (action in actions) new TextContextMenuAction(action.id, action.label, action.enabled, action.separatorBefore)]);
	}
	public function hide():Void {
		if (overlay != null) { overlay.hide(); overlay.dispose(); overlay = null; }
	}
}
