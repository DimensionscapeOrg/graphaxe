package cases.ui;

import gx.events.FocusEvent;
import gx.text.RichTextFormat;
import gx.text.TextFieldAutoSize;
import gx.ui.Mouse;
import gx.ui.MouseCursor;
import gx.ui.TextArea;
import gx.ui.TextInput;
import utest.Assert;
import utest.Test;

class TextEditorControlTest extends Test
{
	public function testTextInputSelectionSurvivesValidation():Void
	{
		var input = new TextInput("Graphaxe");
		input.validate();
		input.setSelection(1, 5);
		input.validate();

		Assert.equals(TextFieldAutoSize.NONE, input.textDisplay.autoSize);
		Assert.equals(1, input.selectionBeginIndex);
		Assert.equals(5, input.selectionEndIndex);
		Assert.equals(5, input.caretIndex);
		Assert.equals(8, input.length);
	}

	public function testCursorOverrideSurvivesFocusAndDisposal():Void
	{
		var input = new TextInput("Graphaxe");
		Mouse.cursor = MouseCursor.CROSSHAIR;
		input.textDisplay.dispatchEvent(new FocusEvent(FocusEvent.FOCUS_IN));
		input.textDisplay.dispatchEvent(new FocusEvent(FocusEvent.FOCUS_OUT));
		var unfocused = Mouse.cursor;
		input.dispose();
		var disposed = Mouse.cursor;
		Mouse.reset();

		Assert.equals(MouseCursor.CROSSHAIR, unfocused);
		Assert.equals(MouseCursor.CROSSHAIR, disposed);
	}

	public function testRunFormatsSurviveValidation():Void
	{
		var area = new TextArea("");
		area.textFormat = new RichTextFormat("_sans", 12, 0xFFFFFF);
		area.validate();
		var field = area.textDisplay;
		field.appendText("said");
		field.appendText("
told");
		field.setTextFormat(new RichTextFormat("_sans", 12, 0xA0A0A4), 5, field.length);
		area.validate();
		area.invalidate();
		area.validate();

		// A run's own colour survives drawing; the control's is still the text's default.
		Assert.equals(0xFFFFFF, field.getTextFormat(0, 4).color);
		Assert.equals(0xA0A0A4, field.getTextFormat(5, field.length).color);

		// Changing the control's format applies it over all the text again.
		area.textFormat = new RichTextFormat("_sans", 12, 0x00FF00);
		area.validate();
		Assert.equals(0x00FF00, field.getTextFormat(5, field.length).color);
	}

	public function testTextAreaScrollAndSelectionSurviveValidation():Void
	{
		var area = new TextArea("One\nTwo\nThree\nFour\nFive\nSix\nSeven");
		area.setSize(180.0, 48.0);
		area.validate();

		Assert.equals(TextFieldAutoSize.NONE, area.textDisplay.autoSize);
		Assert.isTrue(area.textDisplay.maxScrollV > 1);

		// setSelection scrolls the caret into view, so select first, then scroll.
		area.setSelection(4, 12);
		var targetScrollV = area.textDisplay.maxScrollV;
		area.scrollV = targetScrollV;
		area.validate();

		Assert.equals(targetScrollV, area.scrollV);
		Assert.equals(4, area.selectionBeginIndex);
		Assert.equals(12, area.selectionEndIndex);
		Assert.equals(12, area.caretIndex);
	}
}
