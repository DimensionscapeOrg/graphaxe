package cases.ui;

import gx.display.Stage;
import gx.events.Event;
import gx.events.FocusEvent;
import gx.text.RichTextField;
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

	public function testThePromptShowsOnlyWhileTheInputIsEmpty():Void
	{
		var stage = new Stage(400, 200);
		var input = new TextInput();
		stage.addChild(input);
		Assert.equals(1, fields(input).length);

		input.prompt = "Find by name...";
		input.textFormat = new RichTextFormat("_sans", 12, 0x00FF00);
		var prompt = fields(input)[0];
		Assert.equals("Find by name...", prompt.text);
		Assert.isTrue(prompt.visible);
		Assert.equals(0x00FF00, prompt.getTextFormat(0, 4).color);
		Assert.equals(input.textDisplay.y, prompt.y);
		Assert.equals(input.textDisplay.width, prompt.width);
		// It isn't the input's text, and a click goes to the field that is.
		Assert.equals("", input.text);
		Assert.equals(0, input.length);
		Assert.equals(input.textDisplay, input.hitTest(20, 18));

		input.text = "Tom";
		Assert.isFalse(prompt.visible);
		input.text = "";
		Assert.isTrue(prompt.visible);
		input.prompt = null;
		Assert.equals("", input.prompt);
		Assert.isFalse(prompt.visible);
		stage.dispose();
	}

	public function testThePromptGoesWhenTypingStarts():Void
	{
		var stage = new Stage(400, 200);
		var input = new TextInput();
		input.prompt = "Name";
		stage.addChild(input);
		var prompt = fields(input)[0];
		stage.focus = input.textDisplay;
		Assert.isTrue(prompt.visible);
		input.textDisplay.appendText("T");
		stage.broadcastEventWith(Event.ENTER_FRAME);
		Assert.isFalse(prompt.visible);
		stage.dispose();
	}

	public function testAnEditIsHeardOfThoughTheTextWasRead():Void
	{
		var stage = new Stage(400, 200);
		var input = new TextInput("Tom");
		stage.addChild(input);
		var heard:Array<String> = [];
		input.addEventListener(Event.CHANGE, function(_) heard.push(input.text));
		stage.focus = input.textDisplay;

		input.textDisplay.appendText("s");
		Assert.equals("Toms", input.text);
		stage.broadcastEventWith(Event.ENTER_FRAME);
		stage.broadcastEventWith(Event.ENTER_FRAME);
		Assert.same(["Toms"], heard);

		// Drawing reads it too
		input.textDisplay.appendText("k");
		input.invalidate();
		stage.focus = null;
		Assert.same(["Toms", "Tomsk"], heard);

		input.text = "Omsk";
		stage.focus = input.textDisplay;
		stage.broadcastEventWith(Event.ENTER_FRAME);
		Assert.same(["Toms", "Tomsk", "Omsk"], heard);
		stage.dispose();
	}

	public function testAFieldMayBeDisposedAsItsFocusLeavesIt():Void
	{
		// A form that is made again with what was typed in it: the field goes while it is told of its focus.
		var stage = new Stage(400, 200);
		var input = new TextInput("Tom");
		var kept:Array<String> = [];
		input.textDisplay.addEventListener(FocusEvent.FOCUS_OUT, function(_)
		{
			kept.push(input.text);
			input.removeFromParent(true);
		});
		stage.addChild(input);
		stage.focus = input.textDisplay;
		input.textDisplay.appendText("s");
		stage.focus = null;
		stage.broadcastEventWith(Event.ENTER_FRAME);

		Assert.same(["Toms"], kept);
		Assert.isNull(input.parent);
		Assert.isNull(stage.focus);
		stage.dispose();
	}

	public function testAFieldMayBeTakenAwayAsItsFocusLeavesItAndComeBack():Void
	{
		var stage = new Stage(400, 200);
		var input = new TextInput("Tom");
		var leaves = true;
		input.textDisplay.addEventListener(FocusEvent.FOCUS_OUT, function(_) if (leaves) input.removeFromParent());
		stage.addChild(input);
		stage.focus = input.textDisplay;
		stage.focus = null;
		Assert.isNull(input.parent);

		leaves = false;
		stage.addChild(input);
		stage.focus = input.textDisplay;
		input.textDisplay.appendText("s");
		Assert.equals(input.textDisplay, stage.focus);
		stage.focus = null;
		Assert.equals("Toms", input.text);
		stage.dispose();
	}

	static function fields(input:TextInput):Array<RichTextField>
	{
		var host = input.textDisplay.parent;
		return [for (i in 0...host.numChildren) cast host.getChildAt(i)];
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
