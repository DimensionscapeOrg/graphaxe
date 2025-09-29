package gx.ui;

import lime.ui.KeyCode;
import gx.display.DisplayObject;
import gx.display.Sprite;
import gx.events.Event;
import gx.events.KeyboardEvent;
import gx.math.Rectangle;
import gx.text.BitmapFont;
import gx.text.TextField;
import gx.text.TextFieldAutoSize;
import gx.text.TextFormat;
import gx.ui._internal.PressBehavior;
import gx.ui._internal.PressState;
import gx.utils.Align;
import gx.utils.CursorStyle;
import gx.utils.Padding;

/**
 * Themeable push button with optional icon, label, and toggle behavior.
 *
 * @event Event.CHANGE Dispatched when the button's selected state changes.
 * @event Event.TRIGGERED Dispatched when the button is activated by pointer or keyboard input.
 */
class Button extends Control implements IToggleControl
{
	/** Pointer drag distance that cancels the pressed state. */
	public var abortDistance(get, set):Float;
	/** Alpha multiplier used while disabled. */
	public var alphaWhenDisabled(get, set):Float;
	/** Alignment of the content group inside the button. */
	public var contentAlign(get, set):Align;
	/** Current resolved visual control state. */
	public var controlState(get, never):ControlState;
	/** Gap between icon and label. */
	public var gap(get, set):Float;
	/** Optional icon display object. */
	public var icon(get, set):DisplayObject;
	/** Position of the icon relative to the label. */
	public var iconPosition(get, set):Align;
	/** Optional custom label display. */
	public var labelDisplay(get, set):DisplayObject;
	/** Minimum measured height. */
	public var minHeight:Float = 34.0;
	/** Minimum square hit area size. */
	public var minHitAreaSize(get, set):Float;
	/** Minimum measured width. */
	public var minWidth:Float = 92.0;
	/** Content padding. */
	public var padding(default, null):Padding;
	/** Scale applied while pressed. */
	public var scaleWhenDown(get, set):Float;
	/** Scale applied while hovered. */
	public var scaleWhenOver(get, set):Float;
	/** Whether the button is selected. */
	public var selected(get, set):Bool;
	/** Factory used to create per-state skins. */
	public var skinFactory(get, set):ControlState->DisplayObject;
	/** Button label text. */
	public var text(get, set):String;
	/** Bounds of the rendered text inside the button. */
	public var textBounds(get, never):Rectangle;
	/** Shared text format for the internal label. */
	public var textFormat(get, set):TextFormat;
	/** Whether the button behaves as a toggle control. */
	public var toggle(get, set):Bool;

	private var alphaWhenDisabledValue:Float = 0.6;
	private var backgroundHost:Sprite;
	private var behavior:PressBehavior;
	private var contentAlignValue:Align = Align.CENTER;
	private var contentBounds:Rectangle = new Rectangle();
	private var contentContainer:Sprite;
	private var currentIconDisplay:DisplayObject;
	private var currentLabelDisplay:DisplayObject;
	private var currentPressState:PressState = PressState.UP;
	private var currentSkin:DisplayObject;
	private var displayBounds:Rectangle = new Rectangle();
	private var gapValue:Float = 8.0;
	private var iconPositionValue:Align = Align.LEFT;
	private var iconValue:DisplayObject;
	private var internalLabel:TextField;
	private var labelBounds:Rectangle = new Rectangle();
	private var labelDisplayValue:DisplayObject;
	private var scaleWhenDownValue:Float = 0.985;
	private var scaleWhenOverValue:Float = 1.0;
	private var selectedValue:Bool = false;
	private var skinCache:Map<String, DisplayObject> = new Map();
	private var skinFactoryValue:ControlState->DisplayObject;
	private var textBoundsValue:Rectangle = new Rectangle();
	private var textFormatValue:TextFormat = new TextFormat(BitmapFont.MINI, 14.0, 0xFFFFFF);
	private var textValue:String = "";
	private var toggleValue:Bool = false;

	/**
	 * Creates a button.
	 *
	 * @param text Initial label text.
	 * @param applyThemeNow Whether the current theme should be applied immediately.
	 */
	public function new(text:String = "", applyThemeNow:Bool = true)
	{
		super();

		padding = new Padding(12.0, 12.0, 8.0, 8.0);
		padding.addEventListener(Event.CHANGE, onPaddingChanged);

		backgroundHost = new Sprite();
		backgroundHost.interactive = false;
		super.addChild(backgroundHost);

		contentContainer = new Sprite();
		contentContainer.interactive = false;
		super.addChild(contentContainer);

		behavior = new PressBehavior(this, onPressStateChanged, onPressTriggered);
		focusable = true;
		cursor = CursorStyle.POINTER;
		this.text = text;
		addEventListener(KeyboardEvent.KEY_DOWN, onKeyDownButton);

		textFormatValue.addEventListener(Event.CHANGE, onTextFormatChanged);

		if (!applyThemeNow) __setAutomaticTheme(false);
		if (applyThemeNow) applyCurrentTheme();
		invalidate();
	}

	/** Disposes behavior helpers, cached skins, and label listeners. */
	public override function dispose():Void
	{
		removeEventListener(KeyboardEvent.KEY_DOWN, onKeyDownButton);
		if (padding != null) padding.removeEventListener(Event.CHANGE, onPaddingChanged);
		if (behavior != null) behavior.dispose();
		if (textFormatValue != null) textFormatValue.removeEventListener(Event.CHANGE, onTextFormatChanged);
		clearSkinCache();
		super.dispose();
	}

	/** Uses the press behavior's hit-testing rules. */
	public override function hitTest(stageX:Float, stageY:Float):DisplayObject
	{
		validate();
		return behavior.hitTest(stageX, stageY);
	}

	@:noCompletion
	@:dox(hide)
	public override function __hitTestLocal(localX:Float, localY:Float):DisplayObject
	{
		validate();
		return behavior.hitTestLocal(localX, localY);
	}

	@:noCompletion
	@:dox(hide)
	public function resolveLabelForState(_state:ControlState):DisplayObject
	{
		if (labelDisplayValue != null) return labelDisplayValue;
		if (textValue == null || textValue == "") return null;
		return ensureInternalLabel();
	}

	@:noCompletion
	@:dox(hide)
	public function resolveIconForState(_state:ControlState):DisplayObject
	{
		return iconValue;
	}

	@:noCompletion
	@:dox(hide)
	public override function draw():Void
	{
		var state = get_controlState();
		var labelDisplay = resolveLabelForState(state);
		var iconDisplay = resolveIconForState(state);
		var skin = resolveSkin(state);

		if (currentSkin != skin)
		{
			if (currentSkin != null && currentSkin.parent == backgroundHost) backgroundHost.removeChild(currentSkin);
			currentSkin = skin;
			if (currentSkin != null) backgroundHost.addChild(currentSkin);
		}

		syncIconDisplay(iconDisplay);
		syncLabelDisplay(labelDisplay);

		var iconBounds = iconDisplay != null ? iconDisplay.getLocalBounds(contentBounds) : contentBounds.setTo(0.0, 0.0, 0.0, 0.0);
		var activeLabelBounds = labelDisplay != null ? labelDisplay.getLocalBounds(labelBounds) : labelBounds.setTo(0.0, 0.0, 0.0, 0.0);
		var hasIcon = iconDisplay != null;
		var hasLabel = labelDisplay != null;
		var totalWidth = 0.0;
		var totalHeight = 0.0;

		if (hasIcon && hasLabel)
		{
			totalWidth = iconBounds.width + gapValue + activeLabelBounds.width;
			totalHeight = Math.max(iconBounds.height, activeLabelBounds.height);
		}
		else if (hasIcon)
		{
			totalWidth = iconBounds.width;
			totalHeight = iconBounds.height;
		}
		else if (hasLabel)
		{
			totalWidth = activeLabelBounds.width;
			totalHeight = activeLabelBounds.height;
		}

		setMeasuredSize(Math.max(minWidth, totalWidth + padding.left + padding.right), Math.max(minHeight, totalHeight + padding.top + padding.bottom));

		applySizeToSkin(currentSkin, getActualWidth(), getActualHeight());

		var layoutLeft = switch (contentAlignValue)
		{
			case Align.RIGHT: getActualWidth() - padding.right - totalWidth;
			case Align.LEFT: padding.left;
			default: (getActualWidth() - totalWidth) * 0.5;
		};
		var centerY = getActualHeight() * 0.5;

		if (hasIcon && hasLabel)
		{
			if (iconPositionValue == Align.RIGHT && contentAlignValue == Align.LEFT)
			{
				positionDisplay(labelDisplay, padding.left + activeLabelBounds.width * 0.5, centerY);
				positionDisplay(iconDisplay, getActualWidth() - Math.max(iconBounds.width * 0.5, padding.right * 0.5), centerY);
			}
			else if (iconPositionValue == Align.RIGHT)
			{
				positionDisplay(labelDisplay, layoutLeft + activeLabelBounds.width * 0.5, centerY);
				positionDisplay(iconDisplay, layoutLeft + activeLabelBounds.width + gapValue + iconBounds.width * 0.5, centerY);
			}
			else
			{
				positionDisplay(iconDisplay, layoutLeft + iconBounds.width * 0.5, centerY);
				positionDisplay(labelDisplay, layoutLeft + iconBounds.width + gapValue + activeLabelBounds.width * 0.5, centerY);
			}
		}
		else if (hasIcon)
		{
			positionDisplay(iconDisplay, layoutLeft + iconBounds.width * 0.5, centerY);
		}
		else if (hasLabel)
		{
			positionDisplay(labelDisplay, layoutLeft + activeLabelBounds.width * 0.5, centerY);
		}

		var scale = currentPressState == PressState.DOWN ? scaleWhenDownValue : (currentPressState == PressState.OVER ? scaleWhenOverValue : 1.0);
		contentContainer.scaleX = contentContainer.scaleY = scale;
		contentContainer.alpha = enabled ? 1.0 : alphaWhenDisabledValue;
		backgroundHost.scaleX = backgroundHost.scaleY = scale;
		backgroundHost.alpha = enabled ? 1.0 : alphaWhenDisabledValue;

		if (labelDisplay != null) labelDisplay.getBounds(this, textBoundsValue);
		else textBoundsValue.setTo(0.0, 0.0, 0.0, 0.0);
	}

	private function ensureInternalLabel():TextField
	{
		var internalLabelFormat:TextFormat = textFormatValue.clone();
		// Button layout positions the label display as a whole, so the internal
		// auto-sized TextField should measure from a stable left origin instead of
		// re-centering its own glyph run inside the field.
		internalLabelFormat.horizontalAlign = Align.LEFT;

		if (internalLabel == null)
		{
			internalLabel = new TextField(4.0, 4.0, textValue, internalLabelFormat);
			internalLabel.interactive = false;
			internalLabel.tabEnabled = false;
			internalLabel.pixelSnapping = true;
			internalLabel.format = internalLabelFormat;
		}
		else
		{
			internalLabel.text = textValue;
			internalLabel.format = internalLabelFormat;
		}

		internalLabel.autoSize = TextFieldAutoSize.LEFT;
		internalLabel.setRequiresRecomposition();
		return internalLabel;
	}

	private function syncIconDisplay(activeDisplay:DisplayObject):Void
	{
		if (currentIconDisplay == activeDisplay) return;
		if (currentIconDisplay != null && currentIconDisplay.parent == contentContainer)
		{
			contentContainer.removeChild(currentIconDisplay);
		}
		currentIconDisplay = activeDisplay;
		if (currentIconDisplay != null && currentIconDisplay.parent != contentContainer)
		{
			contentContainer.addChild(currentIconDisplay);
		}
	}

	private function syncLabelDisplay(activeDisplay:DisplayObject):Void
	{
		if (currentLabelDisplay == activeDisplay) return;
		if (currentLabelDisplay != null && currentLabelDisplay.parent == contentContainer)
		{
			contentContainer.removeChild(currentLabelDisplay);
		}
		currentLabelDisplay = activeDisplay;
		if (currentLabelDisplay != null && currentLabelDisplay.parent != contentContainer)
		{
			contentContainer.addChild(currentLabelDisplay);
		}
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

	private static function applySizeToSkin(skin:DisplayObject, width:Float, height:Float):Void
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

	private function positionDisplay(display:DisplayObject, centerX:Float, centerY:Float):Void
	{
		if (display == null) return;
		var bounds = display.getLocalBounds(displayBounds);
		var targetX:Float = centerX - (bounds.x + bounds.width * 0.5);
		var targetY:Float = centerY - (bounds.y + bounds.height * 0.5);
		#if (js && html5)
		var textField:TextField = Std.downcast(display, TextField);
		if (textField != null && textField.pixelSnapping)
		{
			var activeRuntime = textField.runtime != null ? textField.runtime : runtime;
			var snapScale:Float = activeRuntime != null && activeRuntime.config != null ? activeRuntime.config.contentScaleFactor : 1.0;
			if (snapScale > 0.0)
			{
				targetX = Math.round(targetX * snapScale) / snapScale;
				targetY = Math.round(targetY * snapScale) / snapScale;
			}
		}
		#end
		display.x = targetX;
		display.y = targetY;
	}

	private function onPressStateChanged(state:PressState):Void
	{
		currentPressState = state;
		invalidate();
	}

	private function onPressTriggered():Void
	{
		if (toggleValue)
		{
			selected = !selectedValue;
		}
		dispatchBubble(Event.TRIGGERED);
	}

	private function onPaddingChanged(_):Void
	{
		invalidate();
	}

	private function onKeyDownButton(event:Event):Void
	{
		if (!enabled || !isFocused) return;
		var keyboardEvent:KeyboardEvent = cast event;
		if (keyboardEvent.keyCode == KeyCode.SPACE || keyboardEvent.keyCode == KeyCode.RETURN || keyboardEvent.keyCode == KeyCode.NUMPAD_ENTER)
		{
			onPressTriggered();
		}
	}

	private function onTextFormatChanged(_):Void
	{
		if (internalLabel != null) internalLabel.format = textFormatValue;
		invalidate();
	}

	private function get_abortDistance():Float
	{
		return behavior.abortDistance;
	}

	private function set_abortDistance(value:Float):Float
	{
		behavior.abortDistance = value;
		return value;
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

	private function get_contentAlign():Align
	{
		return contentAlignValue;
	}

	private function set_contentAlign(value:Align):Align
	{
		if (!Align.isValidHorizontal(value)) value = Align.CENTER;
		contentAlignValue = value;
		invalidate();
		return value;
	}

	private function get_controlState():ControlState
	{
		return ControlState.resolve(selectedValue, enabled, currentPressState == PressState.OVER, currentPressState == PressState.DOWN);
	}

	private function get_gap():Float
	{
		return gapValue;
	}

	private function set_gap(value:Float):Float
	{
		gapValue = value;
		invalidate();
		return value;
	}

	private function get_icon():DisplayObject
	{
		return iconValue;
	}

	private function set_icon(value:DisplayObject):DisplayObject
	{
		if (iconValue == value) return value;
		if (iconValue != null && iconValue.parent == contentContainer) contentContainer.removeChild(iconValue);
		iconValue = value;
		invalidate();
		return value;
	}

	private function get_iconPosition():Align
	{
		return iconPositionValue;
	}

	private function set_iconPosition(value:Align):Align
	{
		iconPositionValue = value == Align.RIGHT ? Align.RIGHT : Align.LEFT;
		invalidate();
		return iconPositionValue;
	}

	private function get_labelDisplay():DisplayObject
	{
		return labelDisplayValue;
	}

	private function set_labelDisplay(value:DisplayObject):DisplayObject
	{
		if (labelDisplayValue == value) return value;
		if (labelDisplayValue != null && labelDisplayValue.parent == contentContainer) contentContainer.removeChild(labelDisplayValue);
		labelDisplayValue = value;
		invalidate();
		return value;
	}

	private function get_minHitAreaSize():Float
	{
		return behavior.minHitAreaSize;
	}

	private function set_minHitAreaSize(value:Float):Float
	{
		behavior.minHitAreaSize = value;
		return value;
	}

	private function get_scaleWhenDown():Float
	{
		return scaleWhenDownValue;
	}

	private function set_scaleWhenDown(value:Float):Float
	{
		scaleWhenDownValue = value;
		invalidate();
		return value;
	}

	private function get_scaleWhenOver():Float
	{
		return scaleWhenOverValue;
	}

	private function set_scaleWhenOver(value:Float):Float
	{
		scaleWhenOverValue = value;
		invalidate();
		return value;
	}

	private function get_selected():Bool
	{
		return selectedValue;
	}

	private function set_selected(value:Bool):Bool
	{
		if (selectedValue == value) return value;
		selectedValue = value;
		invalidate();
		dispatchEventWith(Event.CHANGE);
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
		return textValue;
	}

	private function set_text(value:String):String
	{
		var resolved = value != null ? value : "";
		if (textValue == resolved)
		{
			return textValue;
		}
		textValue = resolved;
		if (internalLabel != null) internalLabel.text = textValue;
		invalidate();
		return textValue;
	}

	private function get_textBounds():Rectangle
	{
		validate();
		return textBoundsValue;
	}

	private function get_textFormat():TextFormat
	{
		return textFormatValue;
	}

	private function set_textFormat(value:TextFormat):TextFormat
	{
		if (value == null) value = new TextFormat(BitmapFont.MINI, 14.0, 0xFFFFFF);
		if (textFormatValue != null && textFormatValue.matches(value)) return value;
		if (textFormatValue != null) textFormatValue.removeEventListener(Event.CHANGE, onTextFormatChanged);
		textFormatValue = value.clone();
		textFormatValue.addEventListener(Event.CHANGE, onTextFormatChanged);
		if (internalLabel != null) internalLabel.format = textFormatValue;
		invalidate();
		return value;
	}

	private function get_toggle():Bool
	{
		return toggleValue;
	}

	private function set_toggle(value:Bool):Bool
	{
		toggleValue = value;
		return value;
	}

	private override function set_enabled(value:Bool):Bool
	{
		var result = super.set_enabled(value);
		behavior.enabled = result;
		invalidate();
		return result;
	}
}
