package cases.ui;

import gx.display.Stage;
import gx.display.Sprite;
import gx.display.Quad;
import gx.events.ContextMenuEvent;
import gx.events.Event;
import gx.events.MouseEvent;
import gx.events.Pointer;
import gx.ui.ContextMenu;
import gx.ui.ContextMenuItem;
import gx.ui.DocumentView;
import gx.text.RichTextFormat;
import gx.text._internal.ui.TextContextMenuOverlay;
import utest.Assert;
import utest.Test;

@:access(gx.ui.ContextMenu)
@:access(gx.text._internal.ui.LinkContextMenu)
@:access(gx.text._internal.ui.TextContextMenuOverlay)
@:access(gx.events.Pointer)
class ContextMenuTest extends Test {
	function click(target:gx.display.DisplayObject, x = 10.0, y = 10.0):Void {
		var pointer = new Pointer(1);
		pointer.currentGlobalX = x; pointer.currentGlobalY = y;
		target.dispatchEvent(new MouseEvent(MouseEvent.RIGHT_CLICK, pointer));
	}
	public function testInheritedMenuDynamicItemsAndOwner():Void {
		var stage = new Stage(700, 400), parent = new Sprite(), child = new Quad(100, 100);
		stage.addChild(parent); parent.addChild(child);
		var menu = parent.contextMenu = new ContextMenu(), selected = 0, opened = 0;
		var item = new ContextMenuItem("Duplicate caption");
		menu.customItems.push(new ContextMenuItem("Duplicate caption", false, false));
		menu.addEventListener(ContextMenuEvent.MENU_SELECT, e -> {
			opened++; Assert.equals(child, e.mouseTarget); Assert.equals(parent, e.contextMenuOwner);
			menu.customItems.push(item);
		});
		item.addEventListener(ContextMenuEvent.MENU_ITEM_SELECT, e -> {
			selected++; Assert.equals(item, e.target); Assert.equals(child, e.mouseTarget); Assert.equals(parent, e.contextMenuOwner);
		});
		click(child);
		Assert.equals(1, opened);
		menu.presenter.overlay.dispatchEvent(new Event(TextContextMenuOverlay.ACTION, false, "custom:1"));
		Assert.equals(1, selected);
		item.enabled = false;
		menu.presenter.overlay.dispatchEvent(new Event(TextContextMenuOverlay.ACTION, false, "custom:1"));
		Assert.equals(1, selected);
		parent.removeChild(child);
		Assert.isNull(menu.presenter.overlay);
		stage.dispose();
	}
	public function testAPressOfAnyButtonElsewhereClosesIt():Void {
		for (press in [MouseEvent.MOUSE_DOWN, MouseEvent.MIDDLE_MOUSE_DOWN, MouseEvent.RIGHT_MOUSE_DOWN]) {
			var stage = new Stage(700, 400), child = new Quad(100, 100);
			stage.addChild(child);
			var menu = child.contextMenu = new ContextMenu();
			menu.customItems.push(new ContextMenuItem("Duplicate caption"));
			click(child);
			Assert.notNull(menu.presenter.overlay);
			Assert.isTrue(menu.presenter.overlay.isShowing());
			stage.dispatchEvent(new MouseEvent(press, new Pointer(1)));
			Assert.isTrue(menu.presenter.overlay == null || !menu.presenter.overlay.isShowing(), press);
			stage.dispose();
		}
	}
	public function testCancelDisableAndClone():Void {
		var stage = new Stage(700, 400), parent = new Sprite(), child = new Quad(100, 100);
		stage.addChild(parent); parent.addChild(child);
		parent.contextMenu = new ContextMenu();
		var menu = child.contextMenu = new ContextMenu();
		menu.customItems.push(new ContextMenuItem("Hidden", false, true, false));
		menu.customItems.push(new ContextMenuItem("Action", true));
		menu.clipboardItems.copy = false;
		menu.hideBuiltInItems();
		var clone = menu.clone();
		clone.customItems[1].caption = "Changed"; clone.clipboardItems.copy = true;
		Assert.equals("Action", menu.customItems[1].caption); Assert.isFalse(menu.clipboardItems.copy);
		Assert.isFalse(clone.builtInsVisible); Assert.isFalse(clone.customItems[0].visible);
		var opened = 0;
		menu.addEventListener(ContextMenuEvent.MENU_SELECT, e -> { opened++; e.preventDefault(); });
		click(child); Assert.equals(1, opened); Assert.isNull(menu.presenter);
		child.contextMenuEnabled = false;
		click(child); Assert.equals(1, opened);
		stage.dispose();
	}
	public function testDocumentMenuPreservesCrossBlockSelectionAndSelectsAll():Void {
		var stage = new Stage(700, 400), view = new DocumentView();
		view.setSize(700, 400);
		view.document.appendText("first paragraph", new RichTextFormat("_sans", 14));
		view.document.appendText("second paragraph", new RichTextFormat("_sans", 14));
		stage.addChild(view); view.validate();
		view.setSelection({block:0, offset:2}, {block:1, offset:5});
		var selected = view.document.selectedText();
		var menu = view.contextMenu = new ContextMenu();
		click(view, 60, 30);
		Assert.equals(selected, view.document.selectedText());
		Assert.equals(2, menu.presenter.overlay._rows.length);
		// Browser unit tests have no Lime application clipboard. Verify the action's availability here;
		// Actual OS clipboard writes require a native application check.
		Assert.equals("copy", menu.presenter.overlay._rows[0].action.id);
		Assert.isTrue(menu.presenter.overlay._rows[0].action.enabled);
		click(view, 60, 30);
		menu.presenter.overlay.dispatchEvent(new Event(TextContextMenuOverlay.ACTION, false, "selectAll"));
		Assert.equals("first paragraph\nsecond paragraph", view.document.selectedText());
		menu.clipboardItems.copy = false;
		click(view, 60, 30); Assert.equals(1, menu.presenter.overlay._rows.length);
		menu.hide(); view.contextMenuEnabled = false;
		click(view, 60, 30); Assert.isNull(menu.presenter.overlay);
		Assert.equals("first paragraph\nsecond paragraph", view.document.selectedText());
		stage.dispose();
	}
	@:access(gx.text.RichTextField)
	public function testSelectableRichTextCustomizationAndResetToDefaults():Void {
		var stage = new Stage(700, 400), field = new gx.text.RichTextField();
		field.text = "selectable text"; field.width = 300; field.height = 80;
		stage.addChild(field); field.setSelection(1, 5);
		var menu = field.contextMenu = new ContextMenu();
		var opened = 0;
		menu.addEventListener(ContextMenuEvent.MENU_SELECT, _ -> opened++);
		field.__showDesktopTextContextMenu(15, 12);
		Assert.equals(1, opened); Assert.equals(2, menu.presenter.overlay._rows.length);
		Assert.equals(1, field.selectionBeginIndex); Assert.equals(5, field.selectionEndIndex);
		menu.hide(); field.contextMenu = null;
		click(field, 15, 12); // Custom menu assignment/reset must not remove the built-in text listener.
		Assert.isTrue(field.hasEventListener(MouseEvent.RIGHT_CLICK));
		field.contextMenuEnabled = false;
		field.__showDesktopTextContextMenu(15, 12); Assert.isNull(ContextMenu.current);
		stage.dispose();
	}
	public function testStaleDocumentAndAncestorOptOut():Void {
		var stage = new Stage(700, 400), parent = new Sprite(), view = new DocumentView();
		stage.addChild(parent); parent.addChild(view); view.setSize(700, 400);
		view.document.appendText("selected text", new RichTextFormat("_sans", 14)); view.validate();
		view.document.selectAll();
		var menu = parent.contextMenu = new ContextMenu(), selected = 0;
		var item = new ContextMenuItem("Action");
		item.addEventListener(ContextMenuEvent.MENU_ITEM_SELECT, _ -> selected++);
		menu.customItems.push(item);
		click(view, 60, 30);
		view.document.clear();
		menu.presenter.overlay.dispatchEvent(new Event(TextContextMenuOverlay.ACTION, false, "custom:2"));
		Assert.equals(0, selected);
		menu.hide(); parent.contextMenuEnabled = false;
		click(view, 60, 30); Assert.isNull(ContextMenu.current);
		stage.dispose();
	}
}
