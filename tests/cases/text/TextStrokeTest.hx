package cases.text;

import gx.text.RichTextField;
import gx.text.extensions.TextDecorationLayer;
import gx.text.extensions.TextFieldExtensions;
import gx.text.extensions.builtin.TextStrokeFormatExtension;
import gx.text.extensions.decoration.TextStrokeDecorationExtension;
import utest.Assert;
import utest.Test;

/**
 * A format's stroke draws by itself: a field whose text carries one draws its outline's glyph copies under the text
 * with no decoration attached, as it draws HTML strikethrough; attaching the decoration only overrides it.
 */
@:access(gx.text.RichTextField)
class TextStrokeTest extends Test {
	static inline final STROKE = 0x112233;

	static function field(stroke:Int):RichTextField {
		var field = new RichTextField();
		var format = field.defaultTextFormat;
		format.size = 20;
		format.color = 0xFFFFFF;
		if (stroke > 0) TextStrokeFormatExtension.setTextStroke(format, STROKE, stroke);
		field.defaultTextFormat = format;
		field.text = "Stroke";
		field._update();
		return field;
	}

	static function glyphCommands(field:RichTextField):Int {
		return field._decorationContext == null ? 0 : field._decorationContext.glyphCommands.length;
	}

	public function testAFormatsStrokeDrawsWithNoDecorationAttached():Void {
		var stroked = field(2);
		Assert.isNull(stroked.extensions);
		Assert.isTrue(glyphCommands(stroked) > 0, "a stroked format drew no outline");
		var command = stroked._decorationContext.glyphCommands[0];
		Assert.equals(STROKE, command.color);
		Assert.equals(TextDecorationLayer.UNDER_TEXT, command.layer);
		// Thickness 2: copies one and two pixels out, in eight directions
		Assert.equals(16, command.offsets.length);
		stroked.dispose();
	}

	public function testTextWithNoStrokeDrawsNoOutline():Void {
		var plain = field(0);
		Assert.equals(0, glyphCommands(plain));
		plain.dispose();
	}

	public function testAnAttachedStrokeDecorationReplacesTheBuiltInOne():Void {
		var builtIn = field(2);
		var attached = new RichTextField();
		attached.extensions = new TextFieldExtensions(null, [new TextStrokeDecorationExtension(0x445566)]);
		var format = attached.defaultTextFormat;
		format.size = 20;
		TextStrokeFormatExtension.setTextStroke(format, STROKE, 2);
		attached.defaultTextFormat = format;
		attached.text = "Stroke";
		attached._update();
		// Drawn once, by the attached decoration, with its color: not again by the field
		Assert.equals(glyphCommands(builtIn), glyphCommands(attached));
		for (command in attached._decorationContext.glyphCommands) Assert.equals(0x445566, command.color);
		builtIn.dispose();
		attached.dispose();
	}

	public function testRemovingTheStrokeClearsTheOutline():Void {
		var stroked = field(2);
		var format = stroked.defaultTextFormat;
		TextStrokeFormatExtension.setTextStroke(format, null, null);
		stroked.defaultTextFormat = format;
		stroked.setTextFormat(format);
		stroked._update();
		Assert.equals(0, glyphCommands(stroked));
		stroked.dispose();
	}
}
