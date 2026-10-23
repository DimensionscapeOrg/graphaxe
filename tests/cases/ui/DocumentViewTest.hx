package cases.ui;

import gx.ui.DocumentView;
import gx.ui.document.DocumentModel;
import gx.ui.document.DocumentIndex;
import gx.text.RichTextFormat;
import gx.text.RichTextField;
import gx.display.Stage;
import gx.display.Quad;
import gx.ui.document.DocumentBlock;
import gx.text._internal.ui.LinkContextMenu;
import gx.text._internal.ui.TextContextMenuOverlay;
import gx.events.Event;
import gx.events.MouseEvent;
import gx.events.Pointer;
import gx.text.events.LinkContextMenuEvent;
import gx.text.events.LinkContextMenuEvent.LinkContextMenuItem;
import utest.Assert;
import utest.Test;

class DocumentViewTest extends Test {
	@:access(gx.text.RichTextField)
	public function testEditableContextMenuCustomizationEvent():Void {
		var stage = new Stage(700, 400), field = new RichTextField();
		field.type = gx.text.TextFieldType.INPUT;
		field.text = "hello world";
		field.width = 300; field.height = 80;
		stage.addChild(field);
		var received = false;
		field.addEventListener(gx.text.events.TextContextMenuEvent.TEXT_CONTEXT_MENU, event -> {
			received = true;
			Assert.equals(5, event.items.length);
			Assert.equals("copy", event.items[0].id);
			Assert.isTrue(event.charIndex >= 0 && event.charIndex <= field.length);
			event.preventDefault();
		});
		field.__showDesktopTextContextMenu(15, 12);
		Assert.isTrue(received);
		Assert.isFalse(RichTextField.__hasTextContextMenu());
		field.dispose();
	}
	@:access(gx.text.RichTextField)
	@:access(gx.events.Pointer)
	@:access(gx.text._internal.ui.LinkContextMenu)
	public function testStandaloneRichTextFieldRightClickPreservesSelection():Void {
		var stage = new Stage(700, 400), field = new RichTextField(), opened = 0;
		field.htmlText = '<a href="event:file">Open file</a>';
		stage.addChild(field);
		field.setSelection(0, 4);
		field.addEventListener(gx.text.events.TextEvent.LINK, event -> { Assert.equals("file", event.text); opened++; });
		var bounds = field.getCharBoundaries(1), pointer = new Pointer(1);
		pointer.currentGlobalX = bounds.x + bounds.width / 2;
		pointer.currentGlobalY = bounds.y + bounds.height / 2;
		field.dispatchEvent(new MouseEvent(MouseEvent.RIGHT_CLICK, pointer));
		Assert.equals(0, opened);
		Assert.equals(0, field.selectionBeginIndex); Assert.equals(4, field.selectionEndIndex);
		Assert.notNull(field._linkContextMenu);
		field._linkContextMenu.overlay.dispatchEvent(new Event(TextContextMenuOverlay.ACTION, false, "open"));
		Assert.equals(1, opened);
		stage.removeChild(field);
		Assert.isNull(field._linkContextMenu.overlay);
		field.dispose(); stage.dispose();
	}
	@:access(gx.ui.DocumentView)
	@:access(gx.events.Pointer)
	@:access(gx.text._internal.ui.LinkContextMenu)
	public function testDocumentRightClickExtensibleMenuPreservesSelection():Void {
		var stage = new Stage(700, 400), view = new DocumentView();
		view.setSize(700, 400);
		view.document.appendHtml('<a href="event:source">source.hx</a>', new RichTextFormat("_sans", 14));
		stage.addChild(view); view.validate();
		view.setSelection({block:0, offset:1}, {block:0, offset:5});
		var selected = view.document.selectedText(), opened = 0;
		view.addEventListener(LinkContextMenuEvent.LINK_CONTEXT_MENU, event -> {
			Assert.equals("event:source", event.url);
			event.items = [new LinkContextMenuItem("reveal", "Show in File Explorer", () -> opened++)];
		});
		var link = view.getVisibleLinks()[0], pointer = new Pointer(1);
		pointer.currentGlobalX = link.x + link.width / 2;
		pointer.currentGlobalY = link.y + link.height / 2;
		view.dispatchEvent(new MouseEvent(MouseEvent.RIGHT_CLICK, pointer));
		Assert.equals(selected, view.document.selectedText());
		Assert.equals(0, opened);
		Assert.notNull(view.linkMenu.overlay);
		view.linkMenu.overlay.dispatchEvent(new Event(TextContextMenuOverlay.ACTION, false, "reveal"));
		Assert.equals(1, opened);
		view.document.clear();
		view.linkMenu.overlay.dispatchEvent(new Event(TextContextMenuOverlay.ACTION, false, "reveal"));
		Assert.equals(1, opened);
		stage.dispose();
	}
	@:access(gx.text._internal.ui.LinkContextMenu)
	public function testLinkContextMenuActionsAndStaleOwner():Void {
		var opened = 0, copied = "";
		var format = new RichTextFormat("_sans", 14);
		format.url = "https://example.invalid/page?q=1&x=2";
		var actions = LinkContextMenu.actions(format, "Example", () -> opened++, value -> copied = value);
		Assert.equals("Open Link", actions[0].label);
		Assert.equals("Copy Link Address", actions[1].label);
		Assert.equals(0, opened);
		actions[1].run(); Assert.equals(format.url, copied);
		actions[0].run(); Assert.equals(1, opened);
		format.url = "event:diff-17";
		actions = LinkContextMenu.actions(format, "Diff", () -> opened++, value -> copied = value);
		Assert.equals("Open", actions[0].label);
		Assert.equals("Copy Link Text", actions[1].label);
		actions[1].run(); Assert.equals("Diff", copied);
		var stage = new Stage(700, 400), menu = new LinkContextMenu(), valid = true;
		menu.show(stage, 100, 100, actions, () -> valid);
		menu.overlay.dispatchEvent(new Event(TextContextMenuOverlay.ACTION, false, "open"));
		Assert.equals(2, opened);
		valid = false;
		menu.overlay.dispatchEvent(new Event(TextContextMenuOverlay.ACTION, false, "open"));
		Assert.equals(2, opened);
		menu.hide(); Assert.isNull(menu.overlay);
		stage.dispose();
	}
	public function testLinkLabelSpansFormattingWithoutCopyingNeighboringText():Void {
		var field = new RichTextField();
		field.htmlText = '<a href="event:details">Open <b>details</b></a> outside';
		var bounds = field.getCharBoundaries(1);
		Assert.equals("Open details", field.getLinkTextAtPoint(bounds.x + bounds.width / 2, bounds.y + bounds.height / 2));
		bounds = field.getCharBoundaries(field.text.length - 1);
		Assert.equals("", field.getLinkTextAtPoint(bounds.x + bounds.width / 2, bounds.y + bounds.height / 2));
		field.dispose();
	}
	@:access(gx.text.RichTextField)
	public function testBareRichTextFieldUsesDefaultBeforeAndOnStage():Void {
		var field = new RichTextField();
		Assert.notNull(field._defaultTextformat);
		Assert.isTrue(field._defaultTextformat != RichTextFormat.defaultTextFormat);
		var stage = new Stage(700, 400);
		stage.addChild(field);
		Assert.isTrue(field._isSetup);
		stage.removeChild(field);
		// A missing format must also recover through the normal stage lifecycle.
		field._defaultTextformat = null;
		stage.addChild(field);
		Assert.notNull(field._defaultTextformat);
		Assert.equals(RichTextFormat.defaultTextFormat.__resolvedColor, field._defaultTextformat.__resolvedColor);
		stage.removeChild(field);
		field.defaultTextFormat = new RichTextFormat("_sans", 19, 0x123456);
		stage.addChild(field);
		Assert.equals(19, field._defaultTextformat.__resolvedSize);
		Assert.equals(0x123456, field._defaultTextformat.__resolvedColor);
		stage.dispose();
	}
	public function testIndexAppendUpdateTruncateAndLookup():Void {
		var index = new DocumentIndex();
		for (i in 0...10000) index.append(i % 7 + 1);
		var expected = 0.0;
		for (i in 0...10000) {
			Assert.floatEquals(expected, index.prefix(i));
			Assert.equals(i, index.at(expected));
			expected += i % 7 + 1;
		}
		index.update(100, 600);
		Assert.floatEquals(expected + 600 - (100 % 7 + 1), index.total());
		index.truncate(20); index.append(9);
		Assert.floatEquals(index.prefix(20) + 9, index.total());
		Assert.equals(20, index.at(index.total() - 1));
		index.reset([3, 7, 2]);
		Assert.floatEquals(12, index.total());
		Assert.equals(1, index.at(3));
	}
	public function testSpliceExpandsAndCollapsesInPlace():Void {
		var format = new RichTextFormat("_sans", 14);
		var model = new DocumentModel();
		for (i in 0...5) model.appendText('row $i', format);
		var scratch = new DocumentModel();
		scratch.appendText([for (i in 0...300) 'output line $i'].join("\n"), format);
		Assert.isTrue(scratch.blocks.length > 1);
		var view = new DocumentView(model);
		view.setSize(500, 300);
		view.validate();
		model.select({block:3, offset:1}, {block:4, offset:2});
		model.splice(2, 0, scratch.blocks);
		Assert.equals(5 + scratch.blocks.length, model.blocks.length);
		Assert.equals("row 1", model.blocks[1].text);
		Assert.equals("row 2", model.blocks[2 + scratch.blocks.length].text);
		Assert.equals("row 3", model.blocks[model.anchor.block].text);
		Assert.equals(2, model.focus.offset);
		Assert.equals(model.blocks.length, model.heights.length);
		view.validate();
		var expanded = model.heights.total();
		model.splice(2, scratch.blocks.length);
		Assert.equals(5, model.blocks.length);
		Assert.equals("row 3", model.blocks[3].text);
		view.validate();
		Assert.isTrue(model.heights.total() < expanded);
		Assert.raises(() -> model.splice(0, 1, [new DocumentBlock([for (_ in 0...2000) "x"].join(""), format)]));
		view.dispose();
	}
	public function testHugeParagraphRetainsTextStylesLinksAndCrossFragmentSelection():Void {
		var model = new DocumentModel();
		var text = [for (_ in 0...10000) "abc & def "].join("");
		model.appendHtml('<b><a href="event:inspect">' + StringTools.htmlEscape(text) + '</a></b>', new RichTextFormat("_sans", 14));
		Assert.isTrue(model.blocks.length > 90);
		for (b in model.blocks) {
			Assert.isTrue(b.text.length <= DocumentModel.MAX_FRAGMENT_LENGTH);
			Assert.equals("event:inspect", b.slices[0].format.url);
			Assert.isTrue(b.slices[0].format.bold);
		}
		model.selectAll(); Assert.equals(text, model.selectedText());
		model.select(model.focus, model.anchor); Assert.equals(text, model.selectedText());
		model.select({block:0, offset:2}, {block:1, offset:4});
		Assert.equals(model.blocks[0].text.substr(2) + model.blocks[1].text.substr(0, 4), model.selectedText());
		Assert.raises(() -> model.append(new DocumentBlock(text, new RichTextFormat("_sans", 14))));
	}
	public function testViewportAndAppendCostsDoNotGrowWithHistory():Void {
		var model = new DocumentModel();
		model.beginUpdate();
		for (i in 0...20000) model.appendText('Message $i: a short transcript paragraph.', new RichTextFormat("_sans", 14));
		model.endUpdate();
		var view = new DocumentView(model);
		view.setSize(700, 400);
		view.validate();
		Assert.isTrue(view.activeRendererCount < 80);
		var before = view.layoutCount;
		model.appendText("new tail", new RichTextFormat("_sans", 14));
		view.validate();
		Assert.isTrue(view.layoutCount - before < 40);
		// Moving away from the bottom releases follow mode before synchronous validation.
		view.verticalScrollPosition = model.heights.prefix(10000);
		view.validate();
		Assert.isFalse(view.followTail);
		Assert.isTrue(view.activeRendererCount < 80);
		var position = view.verticalScrollPosition;
		model.appendText("another tail", new RichTextFormat("_sans", 14));
		view.validate();
		Assert.floatEquals(position, view.verticalScrollPosition);
		var anchor = model.heights.at(Math.max(0, position - view.padding));
		view.setSize(420, 400);
		view.validate();
		Assert.equals(anchor, model.heights.at(Math.max(0, view.verticalScrollPosition - view.padding)));
		model.selectAll();
		Assert.isTrue(model.selectedText().indexOf("Message 0:") == 0);
		view.dispose();
	}
	public function testObjectLayerRecyclesAndDecorationsDoNotAffectHeight():Void {
		var model = new DocumentModel(), format = new RichTextFormat("_sans", 14);
		var objectBlock = new DocumentBlock("Button alternative text", format);
		var objects = 0, overlays = 0;
		objectBlock.objectFactory = () -> { objects++; return new Quad(80, 44, 0xFFFFFF); };
		model.append(objectBlock);
		model.appendText("Text with overlay", format, b -> {
			b.decorationFactory = () -> { overlays++; return new Quad(20, 200, 0xFFFFFF); };
		});
		for (i in 0...200) model.appendText('Paragraph $i', format);
		var view = new DocumentView(model);
		view.followTail = false; view.setSize(600, 160); view.validate();
		Assert.equals(1, objects); Assert.equals(1, overlays);
		Assert.floatEquals(44 + objectBlock.gap, model.heights.height(0));
		Assert.isTrue(model.heights.height(1) < 100);
		view.scrollToEnd(); view.validate();
		view.verticalScrollPosition = 0; view.validate();
		Assert.equals(2, objects); Assert.equals(2, overlays);
		model.selectAll(); Assert.isTrue(StringTools.startsWith(model.selectedText(), "Button alternative text\n"));
		view.dispose();
	}
}
