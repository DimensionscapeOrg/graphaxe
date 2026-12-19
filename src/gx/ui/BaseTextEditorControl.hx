package gx.ui;

import gx.display.DisplayObject;
import gx.display.Sprite;
import gx.events.Event;
import gx.events.FocusEvent;
import gx.events.MouseEvent;
import gx.math.Rectangle;
import gx.text.RichTextField;
import gx.text.RichTextFormat;
import gx.text.TextFieldAutoSize;
import gx.text.TextFieldType;
import gx.utils.Align;
import gx.utils.Padding;

@:dox(hide)
class BaseTextEditorControl extends Control
{
	public var alphaWhenDisabled(get, set):Float;
	public var caretIndex(get, never):Int;
	public var controlState(get, never):ControlState;
	/** Whether the control accepts text edits. Disabled controls may still allow selection. */
	public var editable(get, set):Bool;
	public var length(get, never):Int;
	public var maxChars(get, set):Int;
	public var padding(default, null):Padding;
	public var restrict(get, set):String;
	public var scrollH(get, set):Int;
	public var scrollV(get, set):Int;
	public var selectionBeginIndex(get, never):Int;
	public var selectionEndIndex(get, never):Int;
	public var skinFactory(get, set):ControlState->DisplayObject;
	public var text(get, set):String;
	public var textAlign(get, set):Align;
	public var textDisplay(default, null):RichTextField;
	/**
		The control's text format: what new and typed text starts with. Setting it, changing it or the alignment, or
		replacing the whole `text`, applies it over all the text; drawing doesn't, so runs formatted through
		`textDisplay.setTextFormat` (a chat log's coloured lines) keep their own format.
	**/
	public var textFormat(get, set):RichTextFormat;

	private var alphaWhenDisabledValue:Float = 0.6;
	/** The text the last `Event.CHANGE` was for, which may be older than `textValue`: reading and drawing update that. */
	private var announcedText:String = "";
	private var backgroundHost:Sprite;
	private var currentSkin:DisplayObject;
	private var editableValue:Bool = true;
	private var focusedValue:Bool = false;
	private var hoveredValue:Bool = false;
	private var skinCache:Map<String, DisplayObject> = new Map();
	private var skinFactoryValue:ControlState->DisplayObject;
	private var textAlignValue:Align = Align.LEFT;
	private var textClipHost:Sprite;
	private var textFormatValue:RichTextFormat = new RichTextFormat("_sans", 15, 0x202124);
	/** Whether the control's format still has to be applied over all its text: its format, alignment or text changed. */
	private var textFormatPending:Bool = true;
	private var textValue:String = "";

	public function new(text:String = "", applyThemeNow:Bool = true, ?controlPadding:Padding, multiline:Bool = false, wordWrap:Bool = false,
		textAutoSize:TextFieldAutoSize = TextFieldAutoSize.LEFT, mouseWheelEnabled:Bool = false)
	{
		super();

		padding = controlPadding != null ? controlPadding : new Padding(10.0, 10.0, 6.0, 6.0);
		padding.addEventListener(Event.CHANGE, onPaddingChanged);

		backgroundHost = new Sprite();
		backgroundHost.interactive = false;
		super.addChild(backgroundHost);

		textClipHost = new Sprite();
		textClipHost.interactive = true;
		super.addChild(textClipHost);

		textDisplay = new RichTextField();
		textDisplay.type = editableValue ? TextFieldType.INPUT : TextFieldType.DYNAMIC;
		textDisplay.selectable = true;
		textDisplay.multiline = multiline;
		textDisplay.wordWrap = wordWrap;
		textDisplay.background = false;
		textDisplay.border = false;
		textDisplay.autoSize = textAutoSize;
		textDisplay.mouseWheelEnabled = mouseWheelEnabled;
		textDisplay.defaultTextFormat = textFormatValue;
		textDisplay.text = text == null ? "" : text;
		textDisplay.addEventListener(FocusEvent.FOCUS_IN, onTextFocusIn);
		textDisplay.addEventListener(FocusEvent.FOCUS_OUT, onTextFocusOut);
		textClipHost.addChild(textDisplay);

		textValue = announcedText = textDisplay.text;
		textFormatValue.addEventListener(Event.CHANGE, onTextFormatChanged);

		focusable = false;
		addEventListener(MouseEvent.MOUSE_DOWN, onMouseDown);
		addEventListener(MouseEvent.ROLL_OVER, onRollOver);
		addEventListener(MouseEvent.ROLL_OUT, onRollOut);

		if (!applyThemeNow) __setAutomaticTheme(false);
		if (applyThemeNow) applyCurrentTheme();
		invalidate();
	}

	public override function dispose():Void
	{
		removeEventListener(MouseEvent.MOUSE_DOWN, onMouseDown);
		removeEventListener(MouseEvent.ROLL_OVER, onRollOver);
		removeEventListener(MouseEvent.ROLL_OUT, onRollOut);
		removeEventListener(Event.ENTER_FRAME, onEnterFrame);
		if (padding != null) padding.removeEventListener(Event.CHANGE, onPaddingChanged);
		if (textFormatValue != null) textFormatValue.removeEventListener(Event.CHANGE, onTextFormatChanged);
		if (textDisplay != null)
		{
			textDisplay.removeEventListener(FocusEvent.FOCUS_IN, onTextFocusIn);
			textDisplay.removeEventListener(FocusEvent.FOCUS_OUT, onTextFocusOut);
		}
		clearSkinCache();
		super.dispose();
	}

	function prepareTextEditorDraw():Void
	{
		syncTextFromDisplay(false);
		var state = get_controlState();
		var skin = resolveSkin(state);
		if (currentSkin != skin)
		{
			if (currentSkin != null && currentSkin.parent == backgroundHost) backgroundHost.removeChild(currentSkin);
			currentSkin = skin;
			if (currentSkin != null) backgroundHost.addChild(currentSkin);
		}
		applyTextFormatToDisplay();
	}

	function layoutTextViewport(contentX:Float, contentY:Float, contentWidth:Float, contentHeight:Float):Void
	{
		textClipHost.x = contentX;
		textClipHost.y = contentY;
		textClipHost.clipRect = new Rectangle(0.0, 0.0, contentWidth, contentHeight);
	}

	function layoutTextEditorSurface(contentX:Float, contentY:Float, contentWidth:Float, contentHeight:Float):Void
	{
		layoutTextViewport(contentX, contentY, contentWidth, contentHeight);
		textDisplay.x = 0.0;
		textDisplay.y = 0.0;
		textDisplay.width = contentWidth;
		textDisplay.height = contentHeight;
	}

	function setCommonAlpha():Void
	{
		textClipHost.alpha = enabled ? 1.0 : alphaWhenDisabledValue;
		backgroundHost.alpha = enabled ? 1.0 : alphaWhenDisabledValue;
	}

	function getBackgroundHost():Sprite
	{
		return backgroundHost;
	}

	function getTextClipHost():Sprite
	{
		return textClipHost;
	}

	function getCurrentSkin():DisplayObject
	{
		return currentSkin;
	}

	function afterTextSynchronized():Void {}

	public function setSelection(beginIndex:Int, endIndex:Int):Void
	{
		if (textDisplay != null) textDisplay.setSelection(beginIndex, endIndex);
	}

	public function selectAll():Void
	{
		if (textDisplay != null) textDisplay.setSelection(0, textDisplay.length);
	}

	private function resolveSkin(state:ControlState):DisplayObject
	{
		var stateKey = Std.string(state);
		var cached = skinCache.get(stateKey);
		if (cached != null) return cached;
		if (skinFactoryValue == null) return null;
		cached = skinFactoryValue(state);
		if (cached != null)
		{
			cached.interactive = false;
			skinCache.set(stateKey, cached);
		}
		return cached;
	}

	private function clearSkinCache():Void
	{
		for (skin in skinCache)
		{
			if (skin.parent != null) skin.removeFromParent();
			skin.dispose();
		}
		skinCache = new Map();
		currentSkin = null;
	}

	function applySizeToSkin(skin:DisplayObject, width:Float, height:Float):Void
	{
		if (skin == null) return;
		var resizable:IControlSkin = Std.isOfType(skin, IControlSkin) ? cast skin : null;
		if (resizable != null) resizable.setSize(width, height);
		else
		{
			skin.width = width;
			skin.height = height;
		}
	}

	private function syncTextFromDisplay(dispatchChange:Bool):Void
	{
		if (textDisplay == null) return;
		var next = textDisplay.text == null ? "" : textDisplay.text;
		if (textValue != next)
		{
			textValue = next;
			invalidate();
		}
		afterTextSynchronized();
		if (!dispatchChange || announcedText == textValue) return;
		announcedText = textValue;
		dispatchEventWith(Event.CHANGE);
	}

	/**
		Keeps the control's format as the display's default, for new and typed text, and applies it over all the text only
		when it is pending (`textFormatPending`): drawing must not undo formats set on runs of the text.
	**/
	private function applyTextFormatToDisplay():Void
	{
		if (textDisplay == null || textFormatValue == null) return;
		textFormatValue.horizontalAlign = textAlignValue;
		textDisplay.defaultTextFormat = textFormatValue;
		if (!textFormatPending) return;
		textFormatPending = false;
		textDisplay.textColor = textFormatValue.color == null ? 0x202124 : textFormatValue.color;
		if (textDisplay.length > 0)
		{
			textDisplay.setTextFormat(textFormatValue, 0, textDisplay.length);
		}
	}

	private function onPaddingChanged(_):Void
	{
		invalidate();
	}

	private function onTextFormatChanged(_):Void
	{
		textFormatPending = true;
		applyTextFormatToDisplay();
		invalidate();
	}

	private function onMouseDown(event:MouseEvent):Void
	{
		if (!enabled || textDisplay == null || stage == null) return;
		if (event.target != this) return;
		stage.focus = textDisplay;
	}

	private function onRollOver(_):Void
	{
		if (hoveredValue) return;
		hoveredValue = true;
		invalidate();
	}

	private function onRollOut(_):Void
	{
		if (!hoveredValue) return;
		hoveredValue = false;
		invalidate();
	}

	private function onTextFocusIn(_):Void
	{
		if (focusedValue) return;
		focusedValue = true;
		addEventListener(Event.ENTER_FRAME, onEnterFrame);
		invalidate();
	}

	private function onTextFocusOut(_):Void
	{
		if (!focusedValue) return;
		focusedValue = false;
		syncTextFromDisplay(true);
		removeEventListener(Event.ENTER_FRAME, onEnterFrame);
		invalidate();
	}

	private function onEnterFrame(_):Void
	{
		syncTextFromDisplay(true);
	}

	private function get_alphaWhenDisabled():Float
	{
		return alphaWhenDisabledValue;
	}

	private function set_alphaWhenDisabled(value:Float):Float
	{
		alphaWhenDisabledValue = value;
		invalidate();
		return value;
	}

	private function get_controlState():ControlState
	{
		return ControlState.resolve(focusedValue, enabled, hoveredValue, false);
	}

	private function get_caretIndex():Int
	{
		return textDisplay != null ? textDisplay.caretIndex : 0;
	}

	private function get_length():Int
	{
		return textDisplay != null ? textDisplay.length : 0;
	}

	private function get_maxChars():Int
	{
		return textDisplay != null ? textDisplay.maxChars : 0;
	}

	private function get_editable():Bool
	{
		return editableValue;
	}

	private function set_editable(value:Bool):Bool
	{
		if (editableValue == value) return value;
		editableValue = value;
		if (textDisplay != null)
		{
			textDisplay.type = editableValue ? TextFieldType.INPUT : TextFieldType.DYNAMIC;
		}
		invalidate();
		return editableValue;
	}

	private function set_maxChars(value:Int):Int
	{
		if (textDisplay != null) textDisplay.maxChars = value;
		return value;
	}

	private function get_restrict():String
	{
		return textDisplay != null ? textDisplay.restrict : null;
	}

	private function set_restrict(value:String):String
	{
		if (textDisplay != null) textDisplay.restrict = value;
		return value;
	}

	private function get_scrollH():Int
	{
		return textDisplay != null ? textDisplay.scrollH : 0;
	}

	private function set_scrollH(value:Int):Int
	{
		if (textDisplay != null) textDisplay.scrollH = value;
		return value;
	}

	private function get_scrollV():Int
	{
		return textDisplay != null ? textDisplay.scrollV : 0;
	}

	private function set_scrollV(value:Int):Int
	{
		if (textDisplay != null) textDisplay.scrollV = value;
		return value;
	}

	private function get_skinFactory():ControlState->DisplayObject
	{
		return skinFactoryValue;
	}

	private function set_skinFactory(value:ControlState->DisplayObject):ControlState->DisplayObject
	{
		if (skinFactoryValue == value) return value;
		skinFactoryValue = value;
		clearSkinCache();
		invalidate();
		return value;
	}

	private function get_text():String
	{
		syncTextFromDisplay(false);
		return textValue;
	}

	private function set_text(value:String):String
	{
		var resolved = value == null ? "" : value;
		if (textValue == resolved && (textDisplay == null || textDisplay.text == resolved)) return resolved;
		textValue = announcedText = resolved;
		if (textDisplay != null)
		{
			textDisplay.text = textValue;
			textFormatPending = true;
			applyTextFormatToDisplay();
			afterTextSynchronized();
		}
		invalidate();
		dispatchEventWith(Event.CHANGE);
		return textValue;
	}

	private function get_textAlign():Align
	{
		return textAlignValue;
	}

	private function set_textAlign(value:Align):Align
	{
		if (!Align.isValidHorizontal(value)) value = Align.LEFT;
		if (textAlignValue == value) return textAlignValue;
		textAlignValue = value;
		textFormatPending = true;
		invalidate();
		return textAlignValue;
	}

	private function get_textFormat():RichTextFormat
	{
		return textFormatValue;
	}

	private function get_selectionBeginIndex():Int
	{
		return textDisplay != null ? textDisplay.selectionBeginIndex : 0;
	}

	private function get_selectionEndIndex():Int
	{
		return textDisplay != null ? textDisplay.selectionEndIndex : 0;
	}

	private function set_textFormat(value:RichTextFormat):RichTextFormat
	{
		if (value == null) value = new RichTextFormat("_sans", 15, 0x202124);
		if (textFormatValue != null && RichTextFormat.equals(textFormatValue, value)) return value;
		if (textFormatValue != null) textFormatValue.removeEventListener(Event.CHANGE, onTextFormatChanged);
		textFormatValue = value.clone();
		textFormatValue.addEventListener(Event.CHANGE, onTextFormatChanged);
		textFormatPending = true;
		applyTextFormatToDisplay();
		invalidate();
		return value;
	}

	override function set_enabled(value:Bool):Bool
	{
		var result = super.set_enabled(value);
		if (!result && textDisplay != null && stage != null && stage.focus == textDisplay)
		{
			stage.focus = null;
		}
		invalidate();
		return result;
	}
}
