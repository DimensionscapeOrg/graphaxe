package gx.ui;

import gx.display.DisplayObject;
import gx.display.Sprite;
import gx.events.Event;
import gx.events.PointerEvent;
import gx.events.PointerPhase;
import gx.events.PointerDeviceType;
import gx.events.KeyboardEvent;
import gx.events.EnterFrameEvent;
import gx.events.MouseEvent;
import gx.utils.CursorStyle;
import gx.text.RichTextFormat;
import gx.text._internal.ui.LinkContextMenu;
import gx.text.RichTextField;
import gx.text.events.TextEvent;
import gx.ui.document.DocumentModel;
import gx.ui.document.DocumentBlock;
import gx.ui.document.DocumentPosition;
import gx.system.Clipboard;
import haxe.ds.IntMap;
import lime.ui.KeyCode;

/** Virtualized, selectable rich document with optional inline display objects.
 * Only viewport fragments own textfields. Heights are measured lazily and indexed,
 * preserving the visible anchor as estimates become exact. Selection belongs to the model.
 * @event TextEvent.LINK An event: link was clicked without dragging a selection.
 */
@:access(gx.ui.ScrollContainer)
class DocumentView extends ScrollContainer {
	public var document(default, null):DocumentModel;
	/** Maximum document column width; the scrollbar remains at the viewport edge. */
	public var columnWidth:Float = 900;
	public var padding:Float = 20;
	public var overscan:Float = 160;
	/** Follow appended/streamed text only while the reader stays at the bottom. */
	public var followTail:Bool = true;
	public var activeRendererCount(get, never):Int;
	public var layoutCount(default, null):Int = 0;
	var active = new IntMap<DocumentFragmentRenderer>();
	var pool:Array<DocumentFragmentRenderer> = [];
	var lastWidth = -1.0;
	var lastDrawScroll = 0.0;
	var disposed = false;
	var pointerId = -1;
	var pointerX = 0.0;
	var pointerY = 0.0;
	var pressX = 0.0;
	var pressY = 0.0;
	var dragged = false;
	var pressed:DocumentPosition;
	var selectionUnit = 1;
	var selectionStart:DocumentPosition;
	var selectionEnd:DocumentPosition;
	var previousClickStart:DocumentPosition;
	var previousClickEnd:DocumentPosition;
	var previousTapCount = 0;
	var selectionClickCount = 0;
	var listeningStage:gx.display.Stage;
	var hovering = false;
	var hoverX = 0.0;
	var hoverY = 0.0;
	var linkMenu:LinkContextMenu;

	public function new(?document:DocumentModel) {
		super(false);
		this.document = document == null ? new DocumentModel() : document;
		this.document.changed = onDocumentChanged;
		dragScrollEnabled = false;
		verticalScrollBar = new ScrollBar();
		addEventListener(Event.SCROLL, onScroll);
		addEventListener(PointerEvent.POINTER, onPointerBegin);
		addEventListener(KeyboardEvent.KEY_DOWN, onDocumentKey);
		addEventListener(Event.REMOVED_FROM_STAGE, onRemoved);
		addEventListener(MouseEvent.MOUSE_MOVE, onHover);
		addEventListener(MouseEvent.MOUSE_OVER, onHover);
		addEventListener(MouseEvent.MOUSE_OUT, onHoverOut);
		addEventListener(MouseEvent.RIGHT_CLICK, onContextMenu);

		applyCurrentTheme();
	}
	function get_activeRendererCount():Int { var n = 0; for (_ in active) n++; return n; }
	function onDocumentChanged():Void {
		var removed:Array<Int> = [];
		for (i in active.keys()) if (i >= document.blocks.length || active.get(i).block != document.blocks[i]) removed.push(i);
		for (i in removed) recycle(i);
		invalidate();
	}
	function onScroll(_:Event):Void {
		followTail = contentHeight - viewPortHeight - verticalScrollPosition < 3;
	}
	public function scrollToEnd():Void { followTail = true; invalidate(); }
	public function clear():Void { document.clear(); followTail = true; }
	public override function measureWidth(contentWidth:Float):Float return hasExplicitWidth() ? getExplicitWidth() : minWidth;
	public override function measureHeight(contentHeight:Float):Float return hasExplicitHeight() ? getExplicitHeight() : minHeight;

	public override function draw():Void {
		if (disposed) return;
		if (verticalScrollPositionValue != lastDrawScroll)
			followTail = contentHeightValue - viewPortHeight - verticalScrollPositionValue < 3;
		var anchor = document.heights.at(Math.max(0, verticalScrollPosition - padding));
		var anchorOffset = verticalScrollPosition - padding - document.heights.prefix(anchor);
		var width = hasExplicitWidth() ? getExplicitWidth() : minWidth;
		setContentSize(width, document.heights.total() + padding * 2);
		super.draw();
		var textWidth = Math.max(1, Math.min(columnWidth, viewPortWidth - padding * 2));
		if (textWidth != lastWidth) {
			// Width changes invalidate measurements once; scrolling and appends never scan history.
			lastWidth = textWidth;
			var estimates:Array<Float> = [];
			for (b in document.blocks) {
				estimates.push(Math.max(1, b.estimatedHeight + b.gap));
			}
			document.heights.reset(estimates);
			for (r in active) r.widthKey = -1;
		}
		// A bounded number of passes fills holes when many short blocks replace tall estimates.
		for (_ in 0...4) {
			contentHeightValue = document.heights.total() + padding * 2;
			if (followTail) verticalScrollPositionValue = Math.max(0, contentHeightValue - viewPortHeight);
			else verticalScrollPositionValue = Math.max(0, padding + document.heights.prefix(anchor) + anchorOffset);
			var start = document.heights.at(Math.max(0, verticalScrollPosition - padding - overscan));
			var end = document.heights.at(verticalScrollPosition - padding + viewPortHeight + overscan);
			var removed:Array<Int> = [];
			for (i in active.keys()) if (i < start || i > end || i >= document.blocks.length) removed.push(i);
			for (i in removed) recycle(i);
			var measured = false;
			if (document.blocks.length > 0) for (i in start...end + 1) {
				var block = document.blocks[i];
				var renderer = active.get(i);
				if (renderer == null) {
					renderer = pool.length > 0 ? pool.pop() : new DocumentFragmentRenderer();
					active.set(i, renderer);
				}
				if (renderer.block != block || renderer.widthKey != textWidth) {
					renderer.bind(block, textWidth);
					layoutCount++;
					var height = renderer.measuredHeight + block.gap;
					if (document.heights.height(i) != height) { document.heights.update(i, height); measured = true; }
				}
				// Bind while detached to avoid drawing the previous contents during stage attachment.
				if (renderer.parent == null) __getContentViewUnsafe().addChild(renderer);
				renderer.x = Math.round((viewPortWidth - textWidth) / 2) + (block.alignRight ? textWidth * (1 - block.widthFraction) : 0);
				renderer.y = padding + document.heights.prefix(i);
			}
			if (!measured) break;
		}
		contentHeightValue = document.heights.total() + padding * 2;
		if (followTail) verticalScrollPositionValue = Math.max(0, contentHeightValue - viewPortHeight);
		else verticalScrollPositionValue = Math.max(0, padding + document.heights.prefix(anchor) + anchorOffset);
		super.draw();
		lastDrawScroll = verticalScrollPositionValue;
		updateSelection();
		if (hovering) updateCursorAt(hoverX, hoverY);
	}
	function onHover(event:MouseEvent):Void {
		hovering = true; hoverX = event.globalX; hoverY = event.globalY;
		updateCursorAt(hoverX, hoverY);
	}
	function onHoverOut(_:MouseEvent):Void { hovering = false; cursor = CursorStyle.INHERIT; }
	function updateCursorAt(x:Float, y:Float):Void {
		cursor = CursorStyle.INHERIT;
		if (!enabled || document.blocks.length == 0) return;
		var local = globalToLocal(x, y);
		if (local.x < 0 || local.x >= viewPortWidth || local.y < 0 || local.y >= viewPortHeight) return;
		var pos = positionAt(x, y), r = active.get(pos.block);
		if (r == null || r.block.objectFactory != null || (r.decoration != null && r.decoration.hitTest(x, y) != null)) return;
		var point = r.field.globalToLocal(x, y);
		if (r.field.getCharIndexAtPoint(point.x, point.y) < 0) return;
		cursor = pointerId >= 0 ? CursorStyle.TEXT : (linkAt(x, y) != null ? CursorStyle.POINTER : CursorStyle.TEXT);
	}
	function recycle(i:Int):Void {
		var r = active.get(i);
		active.remove(i);
		r.removeFromParent();
		r.release();
		if (pool.length < 32) pool.push(r); else r.dispose();
	}
	public function setSelection(anchor:DocumentPosition, focus:DocumentPosition):Void {
		document.select(anchor, focus);
		updateSelection();
	}
	function updateSelection():Void {
		var a = document.anchor, b = document.focus;
		if (DocumentModel.compare(a, b) > 0) { a = document.focus; b = document.anchor; }
		for (i in active.keys()) {
			var field = active.get(i).field;
			if (i < a.block || i > b.block) field.setSelection(0, 0);
			else field.setSelection(i == a.block ? a.offset : 0, i == b.block ? b.offset : document.blocks[i].text.length);
		}
	}
	function positionAt(x:Float, y:Float):DocumentPosition {
		var point = globalToLocal(x, y);
		var i = document.heights.at(point.y + verticalScrollPosition - padding);
		var r = active.get(i);
		if (r == null) return {block:i, offset:0};
		var local = r.field.globalToLocal(x, y);
		return {block:i, offset:r.field.getCaretIndexAtPoint(local.x, local.y)};
	}
	function onPointerBegin(event:PointerEvent):Void {
		if (!enabled || pointerId >= 0 || document.blocks.length == 0) return;
		var p = event.getPointer(this, PointerPhase.BEGAN);
		if (p == null || (p.deviceType == PointerDeviceType.MOUSE && p.button != 0)) return;
		var point = globalToLocal(p.globalX, p.globalY);
		if (point.x < 0 || point.x > viewPortWidth || point.y < 0 || point.y > viewPortHeight) return;
		var pos = positionAt(p.globalX, p.globalY);
		if (document.blocks[pos.block].objectFactory != null) return;
		var renderer = active.get(pos.block);
		if (renderer != null && renderer.decoration != null && renderer.decoration.hitTest(p.globalX, p.globalY) != null) return;
		pointerId = p.id;
		pointerX = pressX = p.globalX; pointerY = pressY = p.globalY;
		dragged = false; pressed = pos;
		var word = document.selectionRange(pos, false);
		var continues = p.tapCount > 1 && p.tapCount == previousTapCount + 1 && previousClickStart != null
			&& DocumentModel.compare(word.start, previousClickStart) == 0 && DocumentModel.compare(word.end, previousClickEnd) == 0;
		selectionClickCount = continues ? selectionClickCount + 1 : 1;
		previousTapCount = p.tapCount; previousClickStart = word.start; previousClickEnd = word.end;
		selectionUnit = event.shiftKey ? 1 : Std.int(Math.min(3, selectionClickCount));
		if (selectionUnit > 1) {
			var range = selectionUnit == 2 ? word : document.selectionRange(pos, true);
			selectionStart = range.start; selectionEnd = range.end;
			setSelection(selectionStart, selectionEnd);
		} else setSelection(event.shiftKey ? document.anchor : pos, pos);
		if (stage != null) {
			stage.focus = this;
			listeningStage = stage;
			stage.addEventListener(PointerEvent.POINTER, onPointerDrag);
			stage.addEventListener(EnterFrameEvent.ENTER_FRAME, onDragFrame);
		}
	}
	function onPointerDrag(event:PointerEvent):Void {
		var p = event.getPointer(null, null, pointerId);
		if (p == null || pointerId < 0) return;
		pointerX = p.globalX; pointerY = p.globalY;
		if (Math.abs(pointerX - pressX) + Math.abs(pointerY - pressY) > 4) dragged = true;
		if (dragged) extendSelection(positionAt(pointerX, pointerY));
		if (p.phase == PointerPhase.ENDED || p.phase == PointerPhase.CANCELLED) {
			if (!dragged && selectionUnit == 1 && p.phase == PointerPhase.ENDED) activateLink(pointerX, pointerY);
			finishDrag();
		}
	}
	function extendSelection(position:DocumentPosition):Void {
		if (selectionUnit == 1) { setSelection(document.anchor, position); return; }
		var range = document.selectionRange(position, selectionUnit == 3);
		if (DocumentModel.compare(range.start, selectionStart) < 0) setSelection(selectionEnd, range.start);
		else setSelection(selectionStart, range.end);
	}
	function onDragFrame(event:EnterFrameEvent):Void {
		var point = globalToLocal(pointerX, pointerY);
		var delta = point.y < 0 ? point.y : (point.y > viewPortHeight ? point.y - viewPortHeight : 0.0);
		if (delta == 0) return;
		followTail = false;
		verticalScrollPosition = verticalScrollPosition + Math.max(-1000, Math.min(1000, delta * 8)) * Math.min(event.passedTime, 0.05);
		dragged = true;
		extendSelection(positionAt(pointerX, pointerY));
	}
	function activateLink(x:Float, y:Float):Void {
		var pos = positionAt(x, y);
		if (DocumentModel.compare(pos, pressed) != 0) return;
		var format = linkAt(x, y);
		if (format == null) return;
		if (StringTools.startsWith(format.url, "event:")) dispatchEvent(new TextEvent(TextEvent.LINK, format.url.substr(6)));
		else lime.system.System.openURL(format.url, format.target == null ? "_blank" : format.target);
	}
	function linkAt(x:Float, y:Float):Null<RichTextFormat> {
		if (document.blocks.length == 0) return null;
		var pos = positionAt(x, y);
		var r = active.get(pos.block);
		if (r == null || r.block.objectFactory != null) return null;
		var point = r.field.globalToLocal(x, y);
		var index = r.field.getCharIndexAtPoint(point.x, point.y);
		if (index < 0) return null;
		var format = r.field.getTextFormat(index, index + 1);
		return format.url == null || format.url == "" ? null : format;
	}
	override private function hasDefaultContextMenu():Bool return true;
	override private function onContextMenu(event:MouseEvent):Void {
		onLinkRightClick(event);
		event.stopPropagation();
	}
	function onLinkRightClick(event:MouseEvent):Void {
		if (!enabled || !contextMenuEnabled || stage == null) return;
		var format = linkAt(event.globalX, event.globalY);
		if (format == null) {
			var selected = document.selectedText();
			var copy = new gx.text.events.LinkContextMenuEvent.LinkContextMenuItem("copy", "Copy", () -> Clipboard.text = document.selectedText());
			copy.enabled = selected.length > 0;
			var selectAll = new gx.text.events.LinkContextMenuEvent.LinkContextMenuItem("selectAll", "Select All", () -> { document.selectAll(); updateSelection(); });
			selectAll.enabled = document.blocks.length > 0;
			gx.ui.ContextMenu.showFor(this, event.globalX, event.globalY, [copy, selectAll],
				() -> stage != null && enabled && document.selectedText() == selected);
			return;
		}
		var pos = positionAt(event.globalX, event.globalY), block = document.blocks[pos.block];
		var field = active.get(pos.block).field;
		var point = field.globalToLocal(event.globalX, event.globalY);
		var captured = format.clone();
		if (linkMenu == null) linkMenu = new LinkContextMenu();
		linkMenu.showLink(this, event.globalX, event.globalY, captured, field.getLinkTextAtPoint(point.x, point.y), () -> {
				if (StringTools.startsWith(captured.url, "event:")) dispatchEvent(new TextEvent(TextEvent.LINK, captured.url.substr(6)));
				else lime.system.System.openURL(captured.url, captured.target == null ? "_blank" : captured.target);
			}, () -> stage != null && pos.block < document.blocks.length && document.blocks[pos.block] == block);
		event.stopPropagation();
	}
	/** Visible hyperlink hit targets in stage coordinates, for inspection/accessibility adapters. */
	public function getVisibleLinks():Array<{url:String, text:String, x:Float, y:Float, width:Float, height:Float}> {
		var links = [];
		for (r in active) {
			if (r.block == null || r.block.objectFactory != null) continue;
			var offset = 0;
			for (slice in r.block.slices) {
				if (slice.format.url != null && slice.format.url != "") {
					var rect = r.field.getCharBoundaries(offset);
					if (rect != null) {
						var p = r.field.localToGlobal(rect.x, rect.y);
						var local = globalToLocal(p.x, p.y);
						if (local.y >= 0 && local.y + rect.height <= viewPortHeight)
							links.push({url:slice.format.url, text:slice.text, x:p.x, y:p.y, width:rect.width, height:rect.height});
					}
				}
				offset += slice.text.length;
			}
		}
		return links;
	}
	function onDocumentKey(event:KeyboardEvent):Void {
		if (stage != null && stage.focus != this) return;
		if ((event.ctrlKey || event.commandKey) && !event.altKey) {
			if (event.keyCode == KeyCode.C) { Clipboard.text = document.selectedText(); event.stopImmediatePropagation(); }
			if (event.keyCode == KeyCode.A) { document.selectAll(); updateSelection(); event.stopImmediatePropagation(); }
		}
		if (event.keyCode == KeyCode.ESCAPE) setSelection(document.focus, document.focus);
	}
	function finishDrag():Void {
		pointerId = -1;
		if (listeningStage != null) {
			listeningStage.removeEventListener(PointerEvent.POINTER, onPointerDrag);
			listeningStage.removeEventListener(EnterFrameEvent.ENTER_FRAME, onDragFrame);
			listeningStage = null;
		}
		if (hovering) updateCursorAt(hoverX, hoverY);
	}
	function onRemoved(_:Event):Void {
		if (linkMenu != null) linkMenu.hide();
		hovering = false; cursor = CursorStyle.INHERIT; finishDrag();
	}
	public override function dispose():Void {
		disposed = true;
		finishDrag();
		if (linkMenu != null) linkMenu.hide();
		document.changed = () -> {};
		for (r in pool) r.dispose();
		pool = [];
		removeEventListener(Event.SCROLL, onScroll);
		removeEventListener(PointerEvent.POINTER, onPointerBegin);
		removeEventListener(KeyboardEvent.KEY_DOWN, onDocumentKey);
		removeEventListener(Event.REMOVED_FROM_STAGE, onRemoved);
		removeEventListener(MouseEvent.MOUSE_MOVE, onHover);
		removeEventListener(MouseEvent.MOUSE_OVER, onHover);
		removeEventListener(MouseEvent.MOUSE_OUT, onHoverOut);
		removeEventListener(MouseEvent.RIGHT_CLICK, onContextMenu);

		super.dispose();
	}
}

private class DocumentFragmentRenderer extends Sprite {
	public var field:RichTextField;
	public var block:DocumentBlock;
	public var widthKey:Float = -1;
	public var measuredHeight:Float = 0;
	public var decoration:DisplayObject;
	var background:RoundRectSkin;
	var object:DisplayObject;
	public function new() {
		super();
		background = new RoundRectSkin(1, 1, 0, 1, 0);
		background.interactive = false;
		addChild(background);
		field = new RichTextField();
		field.interactive = false;
		field.selectable = false;
		field.multiline = true;
		field.wordWrap = true;
		addChild(field);
	}
	public function release():Void {
		if (object != null) { object.removeFromParent(true); object = null; }
		if (decoration != null) { decoration.removeFromParent(true); decoration = null; }
		field.text = "";
		block = null; widthKey = -1;
	}
	public function bind(block:DocumentBlock, width:Float):Void {
		if (object != null) { object.removeFromParent(true); object = null; }
		if (decoration != null) { decoration.removeFromParent(true); decoration = null; }
		this.block = block; widthKey = width;
		var outer = Math.max(1, width * block.widthFraction);
		field.defaultTextFormat = block.format;
		field.width = Math.max(1, outer - block.padding * 2);
		field.text = block.objectFactory == null ? block.text : "";
		var offset = 0;
		if (block.objectFactory == null) for (slice in block.slices) {
			field.setTextFormat(slice.format, offset, offset + slice.text.length);
			offset += slice.text.length;
		}
		field.x = field.y = block.padding;
		field.height = Math.max(1, Math.ceil(field.textHeight + 4));
		field.visible = block.objectFactory == null;
		measuredHeight = field.height + block.padding * 2;
		if (block.objectFactory != null) {
			object = block.objectFactory();
			addChild(object);
			object.x = object.y = block.padding;
			if (Std.isOfType(object, Control)) {
				var control:Control = cast object;
				control.width = Math.max(1, outer - block.padding * 2);
				measuredHeight = control.getActualHeight() + block.padding * 2;
			} else measuredHeight = object.height + block.padding * 2;
		}
		background.visible = block.background != null;
		if (block.background != null) background.fillColor = block.background;
		background.cornerRadius = block.backgroundRadius;
		background.setSize(outer, measuredHeight);
		if (block.decorationFactory != null) {
			decoration = block.decorationFactory();
			addChild(decoration);
			decoration.x = block.decorationX + (block.decorationAlignRight ? outer - decoration.width : 0);
			decoration.y = block.decorationY;
		}
	}
}
