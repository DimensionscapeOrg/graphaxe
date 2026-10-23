package cases.ui;

import gx.display.Stage;
import gx.text.RichTextField;
import gx.text.RichTextFormat;
import gx.text.TextFieldType;
import utest.Assert;
import utest.Test;

@:access(gx.text.RichTextField)
@:access(gx.text._internal.renderer.TilemapTextRenderer)
@:access(gx.text._internal.renderer.graphaxe.GraphaxeTextRenderer)
class CaretNavigationTest extends Test {
	public function testArrowToTrailingEmptyLineScrollsGlyphsWithCaret():Void {
		var stage = new Stage(700, 400), field = new RichTextField();
		field.defaultTextFormat = new RichTextFormat("_sans", 16);
		field.type = TextFieldType.INPUT; field.multiline = true; field.wordWrap = true;
		field.width = 400; field.height = 25; field.text = "first\nsecond\n";
		stage.addChild(field); stage.focus = field;
		field.setSelection(field.length - 1, field.length - 1); field._update();
		var before = field.scrollV;
		field._moveCursorRight(); // Real key handling flushes; do not force a redraw in the test.
		Assert.equals(field.length, field.caretIndex);
		Assert.isTrue(field.scrollV > before);
		Assert.isFalse(field._textVisualDirty, "caret scrolling must finish repainting text in the same update");
		var renderer = field._tilemapTextRenderer._renderer;
		for (geometry in renderer._lineGeometry) {
			Assert.floatEquals(geometry.line.baselineY, geometry.baselineY, 0.1);
		}
		field._moveCursorLeft();
		Assert.equals(before, field.scrollV);
		Assert.isFalse(field._textVisualDirty);
		for (geometry in renderer._lineGeometry) Assert.floatEquals(geometry.line.baselineY, geometry.baselineY, 0.1);
		stage.dispose();
	}
	public function testCaretAfterEditingTrailingNewlinesMatchesFreshLayout():Void {
		var stage = new Stage(900, 500), field = new RichTextField();
		field.type = TextFieldType.INPUT; field.multiline = true; field.wordWrap = true;
		field.width = 600; field.height = 300;
		stage.addChild(field); stage.focus = field;
		field.text = "first\nsecond\n";
		for (edit in [{start:6, end:6, text:"inserted "}, {start:0, end:0, text:"prefix\n"},
			{start:2, end:9, text:""}, {start:0, end:0, text:"\n\n"}]) {
			field.replaceText(edit.start, edit.end, edit.text); field._update();
			var fresh = new RichTextField();
			fresh.type = TextFieldType.INPUT; fresh.multiline = true; fresh.wordWrap = true;
			fresh.width = field.width; fresh.height = field.height; fresh.text = field.text; fresh._update();
			field.setSelection(0, 0);
			for (index in 0...field.length + 1) {
				var actual = field.__getCaretPosition(index, 1), expected = fresh.__getCaretPosition(index, 1);
				Assert.floatEquals(expected.x, actual.x, 0.1);
				Assert.floatEquals(expected.y, actual.y, 0.1);
				field._moveCursorRight(); field._update();
			}
			fresh.dispose();
		}
		stage.dispose();
	}
	public function testTextAreaCaretAfterTypingMultipleLines():Void {
		var stage = new Stage(900, 500), area = new gx.ui.TextArea();
		area.setSize(700, 120); stage.addChild(area); area.validate();
		var field = area.textDisplay;
		stage.focus = field;
		var text = "a first line\na second line\n\nend";
		for (index in 0...text.length) { field.replaceSelectedText(text.charAt(index)); area.validate(); }
		field.setSelection(0, 0);
		for (index in 0...text.length + 1) {
			Assert.equals(index, field.caretIndex);
			checkPosition(field, index);
			field._moveCursorRight(); area.validate(); field._update();
		}
		stage.dispose();
	}
	public function testHorizontalArrowsStayAtTextBoundariesAcrossEmptyLines():Void {
		for (width in [75, 600]) for (typed in [false, true])
		for (text in ["abc\n\nxy\n", "a long first line\nx\n\nlast", "first\n\n\n", "one\ntwo\nthree", "first line\nlast "]) {
			var stage = new Stage(700, 400), field = new RichTextField();
			field.defaultTextFormat = new RichTextFormat("_sans", 16);
			field.type = TextFieldType.INPUT; field.multiline = true; field.wordWrap = true;
			field.width = width; field.height = 300;
			stage.addChild(field); stage.focus = field;
			if (typed) for (index in 0...text.length) field.replaceSelectedText(text.charAt(index));
			else field.text = text;
			field._update(); field.setSelection(0, 0);
			for (index in 0...text.length + 1) {
				Assert.equals(index, field.caretIndex);
				checkPosition(field, index);
				field._moveCursorRight(); field._update();
			}
			for (step in 0...text.length + 1) {
				var index = text.length - step;
				Assert.equals(index, field.caretIndex);
				checkPosition(field, index);
				field._moveCursorLeft(); field._update();
			}
			stage.dispose();
		}
	}
	function checkPosition(field:RichTextField, index:Int):Void {
		var position = field.__getCaretPosition(index, field._textEngine.getWrapCaretAffinity());
		var lineIndex = field._textLayout.getCaretLineIndex(index, field._textEngine.getWrapCaretAffinity());
		var line = field._textLayout.lineBoxes[lineIndex];
		Assert.isTrue(position.x >= line.x - 0.1 && position.x <= line.x + line.fullWidth + 0.1,
			'caret $index at ${position.x}, line starts ${line.x}, width ${line.fullWidth}, text ${field.text}');
		if (index == 0 || field.text.charAt(index - 1) == "\n") Assert.floatEquals(line.x, position.x, 0.1);
		Assert.floatEquals(position.x, field._caret.getCaretView().x, 0.1);
	}
}
