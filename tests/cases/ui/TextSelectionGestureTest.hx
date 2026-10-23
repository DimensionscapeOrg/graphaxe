package cases.ui;

import gx.display.Stage;
import gx.events.PointerDeviceType;
import gx.events.PointerPhase;
import gx.events.PointerProcessor;
import gx.math.Point;
import gx.text.TextField;
import gx.text.RichTextField;
import gx.text.RichTextFormat;
import gx.ui.DocumentView;
import utest.Assert;
import utest.Test;

/** Exercise real pointer routing, including releases between consecutive clicks. */
@:access(gx.ui.DocumentView)
@:access(gx.text.TextField)
@:access(gx.text.RichTextField)
class TextSelectionGestureTest extends Test {
	function mouse(processor:PointerProcessor, phase:PointerPhase, point:Point):Void {
		processor.enqueue(0, phase, point.x, point.y, PointerDeviceType.MOUSE, 1, 1, 1, 0);
		processor.advanceTime(0.016);
	}
	function click(processor:PointerProcessor, point:Point):Void {
		mouse(processor, PointerPhase.BEGAN, point);
		mouse(processor, PointerPhase.ENDED, point);
	}
	function charPoint(field:RichTextField, index:Int):Point {
		var bounds = field.getCharBoundaries(index);
		return field.localToGlobal(bounds.x + bounds.width * 0.25, bounds.y + bounds.height * 0.5);
	}
	public function testReadonlyFieldsSelectWordAndLogicalLine():Void {
		for (field in [new TextField(), new RichTextField()]) {
			var stage = new Stage(700, 400), processor = new PointerProcessor(stage);
			field.selectable = true;
			field.width = 350; field.height = 150;
			field.text = "first word here\nsecond line";
			stage.addChild(field);
			field.getTextBounds();
			Assert.isTrue(field.type != gx.text.TextFieldType.INPUT);
			var rich:RichTextField = Std.isOfType(field, RichTextField) ? cast field : field._richProxy;
			rich.multiline = true;
			rich._update();
			var point = charPoint(rich, 8);
			click(processor, point);
			Assert.equals(field.selectionBeginIndex, field.selectionEndIndex);
			click(processor, point);
			Assert.equals("word", field.text.substring(field.selectionBeginIndex, field.selectionEndIndex));
			click(processor, point);
			Assert.equals("first word here", field.text.substring(field.selectionBeginIndex, field.selectionEndIndex));
			processor.dispose(); stage.dispose();
		}
	}
	public function testReadonlyDocumentSelectsWordAndLogicalLine():Void {
		var stage = new Stage(700, 400), view = new DocumentView(), processor = new PointerProcessor(stage);
		view.setSize(700, 400);
		view.document.appendText("first word here\nsecond line", new RichTextFormat("_sans", 14));
		stage.addChild(view); view.validate();
		var point = charPoint(view.active.get(0).field, 8);
		click(processor, point); Assert.equals("", view.document.selectedText());
		click(processor, point); Assert.equals("word", view.document.selectedText());
		click(processor, point); Assert.equals("first word here", view.document.selectedText());
		processor.dispose(); stage.dispose();
	}
	public function testDoubleClickDragExtendsByWholeWordsInEitherDirection():Void {
		var stage = new Stage(700, 400), view = new DocumentView(), processor = new PointerProcessor(stage);
		view.setSize(700, 400);
		view.document.appendText("one two three four", new RichTextFormat("_sans", 14));
		stage.addChild(view); view.validate();
		var field = view.active.get(0).field, point = charPoint(field, 5);
		click(processor, point);
		mouse(processor, PointerPhase.BEGAN, point);
		mouse(processor, PointerPhase.MOVED, charPoint(field, 9));
		Assert.equals("two three", view.document.selectedText());
		mouse(processor, PointerPhase.MOVED, charPoint(field, 1));
		Assert.equals("one two", view.document.selectedText());
		mouse(processor, PointerPhase.ENDED, charPoint(field, 1));
		Assert.equals("one two", view.document.selectedText());
		processor.dispose(); stage.dispose();
	}
	public function testTripleClickDragExtendsByLogicalLines():Void {
		var stage = new Stage(700, 400), view = new DocumentView(), processor = new PointerProcessor(stage);
		view.setSize(700, 400);
		view.document.appendText("first line\nsecond line\nthird line", new RichTextFormat("_sans", 14));
		stage.addChild(view); view.validate();
		var field = view.active.get(0).field, point = charPoint(field, 2);
		click(processor, point); click(processor, point);
		mouse(processor, PointerPhase.BEGAN, point);
		mouse(processor, PointerPhase.MOVED, charPoint(field, 13));
		Assert.equals("first line\nsecond line", view.document.selectedText());
		mouse(processor, PointerPhase.ENDED, charPoint(field, 13));
		processor.dispose(); stage.dispose();
	}
	public function testClickStreakResetsAfterTimeoutAndWhenChangingWords():Void {
		var stage = new Stage(700, 400), view = new DocumentView(), processor = new PointerProcessor(stage);
		view.setSize(700, 400);
		view.document.appendText("a b c", new RichTextFormat("_sans", 14));
		stage.addChild(view); view.validate();
		var field = view.active.get(0).field, point = charPoint(field, 0);
		click(processor, point);
		click(processor, charPoint(field, 2)); // Nearby, but a different word must start a new streak.
		Assert.equals("", view.document.selectedText());
		click(processor, charPoint(field, 2)); Assert.equals("b", view.document.selectedText());
		processor.advanceTime(1);
		click(processor, charPoint(field, 2)); Assert.equals("", view.document.selectedText());
		processor.dispose(); stage.dispose();
	}
	public function testSelectionRangesCrossContinuationFragmentsWithoutJoiningHistory():Void {
		var document = new gx.ui.document.DocumentModel(), format = new RichTextFormat("_sans", 14);
		var word = [for (_ in 0...2100) "x"].join("");
		document.appendText(word + " end\nnext", format);
		document.appendText("separate paragraph", format);
		var range = document.selectionRange({block:1, offset:20}, false);
		document.select(range.start, range.end); Assert.equals(word, document.selectedText());
		range = document.selectionRange({block:1, offset:20}, true);
		document.select(range.start, range.end); Assert.equals(word + " end", document.selectedText());
		var last = document.blocks.length - 2;
		range = document.selectionRange({block:last, offset:document.blocks[last].text.length}, true);
		document.select(range.start, range.end); Assert.equals("next", document.selectedText());
	}
	public function testSelectablePlainFieldAcceptsTextUpdatesAfterPromotion():Void {
		var field = new TextField();
		field.text = "before"; field.selectable = true;
		field.text = "after"; Assert.equals("after", field.text);
		field.selectable = false; Assert.equals("after", field.text);
		field.dispose();
	}
}
