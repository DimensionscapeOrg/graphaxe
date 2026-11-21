package cases.text;

import gx.text.RichTextField;
import gx.text.TextFieldType;
import gx.ui.Label;
import utest.Assert;
import utest.Test;

@:access(gx.text.RichTextField)
@:access(gx.text._internal.renderer.TilemapTextRenderer)
@:access(gx.text._internal.renderer.graphaxe.GraphaxeTextRenderer)
@:access(gx.text._internal.GraphaxeTextMeshRenderer)
class TextFieldSizingTest extends Test {
	static final KEY = "key-" + [for (i in 0...95) "AbCdEfGhIjKlMnOpQrStUvWxYz0123456789_-".charAt(i % 38)].join("");

	static function singleLineInput(width:Float, password:Bool):RichTextField {
		var field = new RichTextField();
		field.type = TextFieldType.INPUT;
		field.multiline = false;
		field.wordWrap = false;
		field.width = width;
		field.height = 24;
		field.displayAsPassword = password;
		return field;
	}

	public function testPasswordFieldMeasuresAndScrollsByItsMask():Void {
		// the mask a password field draws, as plain text of the same length
		var mask = singleLineInput(380, false);
		mask.text = [for (_ in 0...KEY.length) "*"].join("");
		var field = singleLineInput(380, true);
		field.replaceSelectedText(KEY);
		Assert.floatEquals(mask.textWidth, field.textWidth, 0.5);
		Assert.equals(mask.maxScrollH, field.maxScrollH);
		Assert.isTrue(field.scrollH <= field.maxScrollH);
		mask.dispose();
		field.dispose();
	}

	public function testScrolledPasswordFieldDrawsItsMaskUpToTheCaret():Void {
		// a key longer than the field: scrolled to the caret at the end, the mask must fill the field
		var field = singleLineInput(380, true);
		field.replaceSelectedText(KEY);
		field._update();
		var mesh = field._tilemapTextRenderer._renderer._textMeshLayer;
		var advance = field.__getPasswordCharAdvance(field._textLayout.lineBoxes[0].runs[0]);
		var fits = Math.floor((field.width - 4) / advance);
		Assert.isTrue(mesh.contentQuadCount >= fits - 1, 'drew ${mesh.contentQuadCount} mask glyphs where ${fits} fit');
		var data = mesh.primaryContentBatch.vertexData.rawData, lastQuad = mesh.contentQuadCount - 1;
		var lastLeft = Math.POSITIVE_INFINITY;
		for (v in 0...4)
			lastLeft = Math.min(lastLeft, data[(lastQuad * 4 + v) * 8]);
		var caretX = field.__getCaretPosition(field.caretIndex, 0).x;
		Assert.isTrue(Math.abs(lastLeft + advance - caretX) < advance, 'last mask glyph at $lastLeft, caret at $caretX');
		field.dispose();
	}

	public function testSingleLineFieldTakesPastedLinesAsOne():Void {
		// a chat input: lines pasted from elsewhere arrive as one line, each break a space, as a single-line field
		// takes no line break from the keyboard either
		var field = singleLineInput(200, false);
		@:privateAccess field.__pasteText("one\ntwo\r\nthree\rfour");
		Assert.equals("one two three four", field.text);
		field.dispose();
		var many = new RichTextField();
		many.type = TextFieldType.INPUT;
		many.multiline = true;
		many.width = 200;
		@:privateAccess many.__pasteText("one\ntwo");
		Assert.isTrue(many.text != "one two" && many.text.indexOf("two") > 0, 'a multiline field keeps its pasted lines (${many.text})');
		many.dispose();
	}

	public function testPasswordFieldWidenedAfterAPasteShowsNoSpacePastItsMask():Void {
		// pasted before the field has its final width, as when a dialog opens; a mask character
		// much narrower than the text's letters makes any slack from the hidden text show
		var field = singleLineInput(100, true);
		field.passwordChar = ".";
		field.replaceSelectedText(KEY);
		field.__syncLayoutViewport();
		field.width = 380;
		var mask = singleLineInput(380, false);
		mask.text = [for (_ in 0...KEY.length) "."].join("");
		// scrolled no further than the drawn mask needs (not at all when it fits)
		Assert.isTrue(field.scrollH <= mask.maxScrollH, 'scrollH ${field.scrollH}, the mask needs ${mask.maxScrollH}');
		mask.dispose();
		field.dispose();
	}

	public function testAutoSizedFieldReportsItsNewSizeStraightAfterItsText():Void {
		// a chat log stacks lines by their height the moment their text is set: an autosizing field must lay out first
		var field = new RichTextField();
		field.wordWrap = field.multiline = true;
		field.width = 160;
		field.autoSize = gx.text.TextFieldAutoSize.LEFT;
		field.text = "One line";
		var oneLine = field.height;
		field.text = "A line long enough that it wraps onto several lines in a field this narrow, three or four at least";
		var wrapped = field.height;
		Assert.isTrue(wrapped > oneLine * 2, 'reported $wrapped tall after wrapping, $oneLine for one line');
		Assert.floatEquals(field.textHeight + 4, wrapped, 2);
		field.text = "One line";
		Assert.floatEquals(oneLine, field.height, 0.5);
		field.dispose();
	}

	public function testWrappingLabelStaysInsideItsWidth():Void {
		var text = "Loaded 128 levels from C:/Games/A Long Journey/content/levels/index.json (compressed, checked against the manifest)";
		var line = new Label("Using");
		line.draw();
		var label = new Label(text);
		label.wordWrap = true;
		label.width = 200;
		label.draw();
		Assert.equals(200.0, label.textField.width);
		Assert.isTrue(label.textField.height > line.textField.height * 2, 'wrapped to ${label.textField.height}, one line is ${line.textField.height}');
		Assert.equals(label.textField.height, label.getActualHeight());
		line.dispose();
		label.dispose();
	}

	public function testLabelWithoutWordWrapKeepsOneLine():Void {
		var label = new Label("A label that is a good deal wider than the width it is given");
		label.width = 120;
		label.draw();
		Assert.isTrue(label.textField.width > 120, "the text still measures one line");
		label.dispose();
	}
}
