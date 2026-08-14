package cases.ui;

import gx.text.TextFieldAutoSize;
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
