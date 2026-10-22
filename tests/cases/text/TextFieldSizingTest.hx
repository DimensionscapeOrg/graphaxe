package cases.text;

import gx.text.RichTextField;
import gx.text.TextFieldType;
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
}
