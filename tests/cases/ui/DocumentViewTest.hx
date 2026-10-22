package cases.ui;

import gx.ui.DocumentView;
import gx.ui.document.DocumentModel;
import gx.ui.document.DocumentIndex;
import gx.text.RichTextFormat;
import gx.text.RichTextField;
import gx.display.Stage;
import gx.display.Quad;
import gx.ui.document.DocumentBlock;
import utest.Assert;
import utest.Test;

class DocumentViewTest extends Test {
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
