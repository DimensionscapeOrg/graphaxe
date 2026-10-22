package gx.ui;

import gx.events.Event;
import gx.text.TextField;
import gx.text.TextFieldAutoSize;
import gx.text.TextFormat;

/**
 * Lightweight UI label built on top of {@link gx.text.TextField}.
 */
class Label extends Control
{
	/** Auto-size mode used when no explicit width/height is set. */
	public var autoSize(get, set):TextFieldAutoSize;
	/** Label text. */
	public var text(get, set):String;
	/** Underlying text field used for rendering. */
	public var textField(default, null):TextField;
	/** Shared text format. */
	public var textFormat(get, set):TextFormat;
	/**
	 * Whether the text wraps inside an explicit width, the label then growing in height to fit it.
	 * Without it (the default), a label with an explicit width but no explicit height still sizes
	 * its text to one line.
	 */
	public var wordWrap(get, set):Bool;

	private var autoSizeValue:TextFieldAutoSize = TextFieldAutoSize.LEFT;
	private var textFormatValue:TextFormat = new TextFormat();
	private var textValue:String = "";
	private var wordWrapValue:Bool = false;

	/**
	 * Creates a label.
	 *
	 * @param text Initial label text.
	 * @param applyThemeNow Whether the current theme should be applied immediately.
	 */
	public function new(text:String = "", applyThemeNow:Bool = true)
	{
		super();

		interactive = false;
		textField = new TextField(4.0, 4.0, text, textFormatValue.clone());
		textField.interactive = false;
		addChild(textField);

		textValue = text == null ? "" : text;
		textFormatValue.addEventListener(Event.CHANGE, onTextFormatChanged);
		if (applyThemeNow) applyCurrentTheme();
		invalidate();
	}

	/** Removes format listeners and disposes the label. */
	public override function dispose():Void
	{
		if (textFormatValue != null) {
			textFormatValue.removeEventListener(Event.CHANGE, onTextFormatChanged);
		}
		super.dispose();
	}

	/** Measures and updates the underlying text field. */
	public override function draw():Void
	{
		textField.format = textFormatValue;
		textField.text = textValue;

		var explicitWidth:Null<Float> = getExplicitWidth();
		var explicitHeight:Null<Float> = getExplicitHeight();
		var wrapsInWidth:Bool = wordWrapValue && explicitWidth != null && explicitHeight == null;
		if (wrapsInWidth) textField.wordWrap = true;
		textField.__fixedWidthAutoSize = wrapsInWidth;
		if (explicitWidth == null && explicitHeight == null) {
			textField.autoSize = autoSizeValue;
			// Auto-sized fields already measure both axes during real text/style changes.
			// Resetting their measured dimensions forces two redundant compositions on color edits.
			if (autoSizeValue == TextFieldAutoSize.NONE) {
				textField.width = 1.0;
				textField.height = 1.0;
			}
			setMeasuredSize(textField.width, textField.height);
		} else {
			textField.autoSize = TextFieldAutoSize.NONE;
			if (explicitWidth != null) {
				textField.width = explicitWidth;
			} else {
				textField.autoSize = autoSizeValue;
				textField.width = 1.0;
			}

			if (explicitHeight != null) {
				textField.height = explicitHeight;
			} else {
				textField.autoSize = autoSizeValue;
				textField.height = 1.0;
			}

			setMeasuredSize(explicitWidth != null ? explicitWidth : textField.width, explicitHeight != null ? explicitHeight : textField.height);
		}
	}

	private function onTextFormatChanged(event:Event):Void
	{
		invalidate();
	}

	private function get_autoSize():TextFieldAutoSize
	{
		return autoSizeValue;
	}

	private function set_autoSize(value:TextFieldAutoSize):TextFieldAutoSize
	{
		var resolvedValue:TextFieldAutoSize = value == null ? TextFieldAutoSize.LEFT : value;
		if (autoSizeValue == resolvedValue) return autoSizeValue;
		autoSizeValue = resolvedValue;
		invalidate();
		return autoSizeValue;
	}

	private function get_wordWrap():Bool
	{
		return wordWrapValue;
	}

	private function set_wordWrap(value:Bool):Bool
	{
		if (wordWrapValue == value) return wordWrapValue;
		wordWrapValue = value;
		invalidate();
		return wordWrapValue;
	}

	private function get_text():String
	{
		return textValue;
	}

	private function set_text(value:String):String
	{
		var resolvedValue:String = value == null ? "" : value;
		if (textValue == resolvedValue) return textValue;
		textValue = resolvedValue;
		invalidate();
		return textValue;
	}

	private function get_textFormat():TextFormat
	{
		return textFormatValue;
	}

	private function set_textFormat(value:TextFormat):TextFormat
	{
		if (value == null) value = new TextFormat();
		if (textFormatValue != null && textFormatValue.matches(value)) return value;
		textFormatValue.copyFrom(value);
		invalidate();
		return value;
	}
}
