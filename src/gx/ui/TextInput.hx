package gx.ui;

import gx.text.RichTextField;
import gx.text.TextFieldAutoSize;
import gx.utils.Align;
import gx.utils.Padding;

/**
 * Single-line editable text input with themeable chrome and stable outer bounds.
 *
 * The control owns background, border, padding, alignment, and focus, while
 * the embedded rich text field remains the actual editor.
 *
 * @event Event.CHANGE Dispatched when the text value changes.
 */
class TextInput extends BaseTextEditorControl
{
	private static inline final TEXT_VERTICAL_BUFFER:Float = 2.0;

	/** Whether the text is displayed as password bullets. */
	public var displayAsPassword(get, set):Bool;
	/** Minimum measured height. */
	public var minHeight:Float = 36.0;
	/** Minimum measured width. */
	public var minWidth:Float = 160.0;
	/** Quiet words shown while the input is empty, such as what to type. They are never part of `text`. */
	public var prompt(get, set):String;
	/** How strongly the prompt is drawn, in the text's own color: 0 is clear, 1 as strong as the text. */
	public var promptAlpha(get, set):Float;
	/** Vertical text alignment inside the padded content area. */
	public var verticalAlign(get, set):Align;

	private var promptAlphaValue:Float = 0.5;
	private var promptDisplay:RichTextField;
	private var promptValue:String = "";
	private var verticalAlignValue:Align = Align.CENTER;

	/**
	 * Creates a text input.
	 *
	 * @param text Initial plain text value.
	 * @param applyThemeNow Whether the current theme should be applied immediately.
	 */
	public function new(text:String = "", applyThemeNow:Bool = true)
	{
		super(text, applyThemeNow, new Padding(10.0, 10.0, 6.0, 6.0), false, false, TextFieldAutoSize.NONE, false);
	}

	@:noCompletion
	@:dox(hide)
	public override function draw():Void
	{
		prepareTextEditorDraw();

		var measuredTextWidth = Math.max(1.0, textDisplay.textWidth + 8.0);
		var textHeight = Math.max(1.0, textDisplay.textHeight);
		var measuredTextHeight = textHeight + TEXT_VERTICAL_BUFFER * 2.0;
		setMeasuredSize(Math.max(minWidth, measuredTextWidth + padding.left + padding.right), Math.max(minHeight, measuredTextHeight + padding.top + padding.bottom));

		var actualWidth = getActualWidth();
		var actualHeight = getActualHeight();
		applySizeToSkin(getCurrentSkin(), actualWidth, actualHeight);

		var contentX = padding.left;
		var contentWidth = Math.max(1.0, actualWidth - padding.left - padding.right);
		var contentHeight = Math.max(1.0, actualHeight - padding.top - padding.bottom);
		var editorHeight = Math.max(contentHeight + TEXT_VERTICAL_BUFFER * 2.0, textHeight + TEXT_VERTICAL_BUFFER * 2.0);
		var verticalOffset = switch (verticalAlignValue)
		{
			case Align.TOP: 0.0;
			case Align.BOTTOM: contentHeight - textHeight;
			default: (contentHeight - textHeight) * 0.5;
		};

		layoutTextViewport(contentX, padding.top, contentWidth, contentHeight);
		textDisplay.x = 0.0;
		textDisplay.y = Math.floor(verticalOffset - TEXT_VERTICAL_BUFFER);
		textDisplay.width = contentWidth;
		textDisplay.height = editorHeight;
		layoutPrompt();

		setCommonAlpha();
	}

	/** The prompt is a second field laid over the editor's, so its words sit where typed ones will. */
	private function layoutPrompt():Void
	{
		var shown = promptValue != "" && textValue == "";
		if (promptDisplay == null)
		{
			if (!shown) return;
			promptDisplay = new RichTextField();
			promptDisplay.interactive = false;
			promptDisplay.selectable = false;
			promptDisplay.autoSize = TextFieldAutoSize.NONE;
			getTextClipHost().addChildAt(promptDisplay, 0);
		}
		promptDisplay.visible = shown;
		if (!shown) return;
		promptDisplay.defaultTextFormat = textFormatValue;
		if (promptDisplay.text != promptValue) promptDisplay.text = promptValue;
		promptDisplay.textColor = textDisplay.textColor;
		promptDisplay.setTextFormat(textFormatValue, 0, promptDisplay.length);
		promptDisplay.alpha = promptAlphaValue;
		promptDisplay.x = textDisplay.x;
		promptDisplay.y = textDisplay.y;
		promptDisplay.width = textDisplay.width;
		promptDisplay.height = textDisplay.height;
	}

	private function get_displayAsPassword():Bool
	{
		return textDisplay != null && textDisplay.displayAsPassword;
	}

	private function set_displayAsPassword(value:Bool):Bool
	{
		if (textDisplay != null) textDisplay.displayAsPassword = value;
		invalidate();
		return value;
	}

	private function get_prompt():String
	{
		return promptValue;
	}

	private function set_prompt(value:String):String
	{
		if (value == null) value = "";
		if (promptValue == value) return value;
		promptValue = value;
		invalidate();
		return value;
	}

	private function get_promptAlpha():Float
	{
		return promptAlphaValue;
	}

	private function set_promptAlpha(value:Float):Float
	{
		if (promptAlphaValue == value) return value;
		promptAlphaValue = value;
		invalidate();
		return value;
	}

	private function get_verticalAlign():Align
	{
		return verticalAlignValue;
	}

	private function set_verticalAlign(value:Align):Align
	{
		if (!Align.isValidVertical(value)) value = Align.CENTER;
		if (verticalAlignValue == value) return verticalAlignValue;
		verticalAlignValue = value;
		invalidate();
		return verticalAlignValue;
	}
}
