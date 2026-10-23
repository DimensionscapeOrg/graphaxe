# Context menus

Every `DisplayObject` can have a `gx.ui.ContextMenu`. Descendants use the nearest
attached menu. `ContextMenuEvent.mouseTarget` identifies the clicked object;
`contextMenuOwner` identifies the object to which the menu is attached.

```haxe
import gx.ui.ContextMenu;
import gx.ui.ContextMenuItem;
import gx.events.ContextMenuEvent;

var menu = new ContextMenu();
var copyPath = new ContextMenuItem("Copy path", true);
copyPath.addEventListener(ContextMenuEvent.MENU_ITEM_SELECT, event -> {
    gx.system.Clipboard.text = selectedPath;
});
menu.customItems.push(copyPath);
menu.addEventListener(ContextMenuEvent.MENU_SELECT, event -> {
    copyPath.enabled = selectedPath != null;
});
view.contextMenu = menu;
```

`MENU_SELECT` fires on the menu before opening. Add/remove/reorder `customItems`,
change captions, `enabled`, `visible`, and `separatorBefore`, or call
`event.preventDefault()` to cancel. Item selection fires on the chosen item.
Duplicate captions are supported. `clone()` copies configuration and item values,
including clipboard settings, without copying event listeners.

Selectable textfields and `DocumentView` supply Copy and Select All automatically;
editable text also supplies Cut, Paste, and Delete. Actions respect selection,
password protection, and editability. Document actions operate on the whole
document selection, including fragments currently outside the viewport.
Right-clicking preserves an existing selection.

`contextMenuEnabled = false` disables menus for an object's subtree without
disabling selection. Setting `contextMenu = null` restores automatic text menus
(or an ancestor's custom menu). `menu.clipboardItems.copy = false` removes Copy;
the other clipboard flags work the same way. `clipboardMenu = false` removes all
clipboard actions. `hideBuiltInItems()` removes all automatic text/link actions,
leaving custom items. An empty menu produces no popup.

This is an AIR-style subset, not a Flash player emulation. It intentionally has
no player controls such as Play, Rewind, or Quality. GraphAxe's text clipboard
menus are enabled by default. Existing `TextContextMenuEvent` and
`LinkContextMenuEvent` listeners remain supported for text-position/link-specific
customization before the shared menu opens.

Desktop targets use Lime's native popup where supported; otherwise the shared
GraphAxe overlay is used. On HTML5, ordinary text retains the browser's text menu;
attaching an explicit GraphAxe menu opts into the shared overlay. Menus close when
their target leaves the stage. Actions against detached targets or changed text
are ignored. Menus do not take ownership of application menu items.
