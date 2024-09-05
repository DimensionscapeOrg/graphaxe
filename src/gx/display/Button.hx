package gx.display;

import gx.math.Rectangle;
import gx.display._internal.ButtonBehavior;
import gx.text.BitmapFont;
import gx.text.TextField;
import gx.text.TextFormat;
import gx.textures.Texture;
import gx.textures.TextureSmoothing;

/**
 * Skinnable texture-backed push button with optional icon, label, and overlay content.
 */
class Button extends Sprite
{
	/** Drag distance at which the active press is aborted. */
	public var abortDistance(get, set):Float;
	/** Alpha multiplier applied while the button is disabled. */
	public var alphaWhenDisabled(get, set):Float;
	/** Uniform color tint applied to the background image. */
	public var color(get, set):Int;
	/** Optional texture displayed for the disabled state. */
	public var disabledState(get, set):Texture;
	/** Optional texture displayed for the down state. */
	public var downState(get, set):Texture;
	/** Whether the button is enabled and interactive. */
	public var enabled(get, set):Bool;
	/** Optional leading icon display object. */
	public var icon(default, null):DisplayObject;
	/** Optional label display object. */
	public var label(default, null):DisplayObject;
	/** Minimum square hit area size. */
	public var minHitAreaSize(get, set):Float;
	/** Optional texture displayed for the over state. */
	public var overState(get, set):Texture;
	/** Optional overlay display object rendered above the main content. */
	public var overlay(get, set):DisplayObject;
	/** Whether text content uses pixel snapping. */
	public var pixelSnapping(get, set):Bool;
	/** Grid mode forwarded to the background image. */
	public var gridMode(get, set):GridMode;
	/** Scale multiplier applied while pressed. */
	public var scaleWhenDown(get, set):Float;
	/** Scale multiplier applied while hovered. */
	public var scaleWhenOver(get, set):Float;
	/** Current visual state. */
	public var state(get, set):ButtonState;
	/** Convenience text content for the internal label field. */
	public var text(get, set):String;
	/** Bounds of the current label in button coordinates. */
	public var textBounds(get, never):Rectangle;
	/** Text format used by the internal label field. */
	public var textFormat(get, set):TextFormat;
	/** Texture smoothing forwarded to the background image. */
	public var textureSmoothing(get, set):TextureSmoothing;
	/** Default up-state texture. */
	public var upState(get, set):Texture;

	private static inline var CONTENT_GAP:Float = 8.0;

	private var _alphaWhenDisabled:Float = 0.5;
	private var _disabledState:Texture;
	private var _downState:Texture;
	private var _overState:Texture;
	private var _overlay:DisplayObject;
	private var _pixelSnapping:Bool = true;
	private var _scaleWhenDown:Float = 0.97;
	private var _scaleWhenOver:Float = 1.0;
	private var _text:String = "";
	private var _textBounds:Rectangle = new Rectangle();
	private var _textField:TextField = null;
	private var _textFormat:TextFormat = new TextFormat(BitmapFont.MINI, 14.0, 0xFFFFFF);
	private var _upState:Texture;
	private var background:Image;
	private var behavior:ButtonBehavior;
	private var contentBounds:Rectangle = new Rectangle();
	private var contentContainer:Sprite;
	private var displayBounds:Rectangle = new Rectangle();
	private var labelBounds:Rectangle = new Rectangle();

	/**
	 * Creates a button from one or more state textures.
	 *
	 * @param upState Default up-state texture.
	 * @param textOrDownState Optional label text or down-state texture.
	 * @param downStateOrOverState Optional down-state or over-state texture depending on the second argument.
	 * @param overStateOrDisabledState Optional over-state or disabled-state texture depending on the second argument.
	 * @param disabledState Optional disabled-state texture.
	 */
	public function new(upState:Texture, textOrDownState:Dynamic = null, ?downStateOrOverState:Texture, ?overStateOrDisabledState:Texture, ?disabledState:Texture)
	{
		super();

		var initialText:String = null;
		_upState = upState;

		if (Std.isOfType(textOrDownState, String) || textOrDownState == null)
		{
			initialText = cast textOrDownState;
			_downState = downStateOrOverState;
			_overState = overStateOrDisabledState;
			_disabledState = disabledState;
		}
		else
		{
			_downState = cast textOrDownState;
			_overState = downStateOrOverState;
			_disabledState = overStateOrDisabledState;
		}

		background = new Image(upState);
		addChild(background);

		contentContainer = new Sprite();
		addChild(contentContainer);

		behavior = new ButtonBehavior(this, refreshVisualState);
		refreshVisualState(ButtonState.UP);

		if (initialText != null)
		{
			text = initialText;
		}
	}

	/** Disposes internal behavior helpers and child content. */
	public override function dispose():Void
	{
		if (behavior != null) behavior.dispose();
		super.dispose();
	}

	/**
	 * Replaces the button icon.
	 *
	 * @param value New icon display object, or `null`.
	 * @return The assigned icon.
	 */
	public function setIcon(value:DisplayObject):DisplayObject
	{
		if (icon == value) return value;
		if (icon != null) contentContainer.removeChild(icon);
		icon = value;
		if (icon != null) contentContainer.addChild(icon);
		layoutContent();
		return value;
	}

	/**
	 * Replaces the button label display object.
	 *
	 * @param value New label display object, or `null`.
	 * @return The assigned label.
	 */
	public function setLabel(value:DisplayObject):DisplayObject
	{
		if (label == value) return value;
		if (label != null) contentContainer.removeChild(label);
		label = value;
		if (label != null) contentContainer.addChild(label);
		layoutContent();
		return value;
	}

	/**
	 * Resizes the button back to its texture frame and relayouts content.
	 *
	 * @param resetTextBounds If `true`, clears cached text bounds before layout.
	 */
	public function readjustSize(resetTextBounds:Bool = true):Void
	{
		if (background != null && background.texture != null)
		{
			background.width = background.texture.frameWidth;
			background.height = background.texture.frameHeight;
		}

		if (_textField != null)
		{
			_textField.width = background.width;
			_textField.height = background.height;
		}

		if (resetTextBounds) _textBounds.setTo(0.0, 0.0, 0.0, 0.0);
		layoutContent();
	}

	/** Performs button-specific hit testing that honors expanded hit area settings. */
	public override function hitTest(stageX:Float, stageY:Float):DisplayObject
	{
		return behavior.hitTest(stageX, stageY);
	}

	@:dox(hide)
	@:noCompletion
	public override function __hitTestLocal(localX:Float, localY:Float):DisplayObject
	{
		return behavior != null ? behavior.hitTestLocal(localX, localY) : super.__hitTestLocal(localX, localY);
	}

	private function ensureTextField():TextField
	{
		if (_textField == null)
		{
			_textField = new TextField(background.width, background.height, _text, _textFormat.clone());
			_textField.interactive = false;
			_textField.pixelSnapping = _pixelSnapping;
		}
		else
		{
			_textField.width = background.width;
			_textField.height = background.height;
			_textField.format = _textFormat;
			_textField.text = _text;
			_textField.pixelSnapping = _pixelSnapping;
		}

		return _textField;
	}

	private function layoutContent():Void
	{
		if (background == null) return;

		var centerX = background.width * 0.5;
		var centerY = background.height * 0.5;

		if (icon != null && label != null)
		{
			var iconBounds = icon.getLocalBounds(contentBounds);
			var currentLabelBounds = label.getLocalBounds(labelBounds);
			var totalWidth = iconBounds.width + CONTENT_GAP + currentLabelBounds.width;
			positionDisplay(icon, centerX - totalWidth * 0.5 + iconBounds.width * 0.5, centerY);
			positionDisplay(label, centerX + totalWidth * 0.5 - currentLabelBounds.width * 0.5, centerY);
		}
		else if (icon != null)
		{
			positionDisplay(icon, centerX, centerY);
		}
		else if (label != null)
		{
			positionDisplay(label, centerX, centerY);
		}

		if (label != null)
		{
			label.getBounds(this, _textBounds);
		}
		else
		{
			_textBounds.setTo(0.0, 0.0, 0.0, 0.0);
		}
	}

	private function positionDisplay(display:DisplayObject, centerX:Float, centerY:Float):Void
	{
		var bounds = display.getLocalBounds(displayBounds);
		display.x = centerX - (bounds.x + bounds.width * 0.5);
		display.y = centerY - (bounds.y + bounds.height * 0.5);
	}

	private function refreshVisualState(state:ButtonState):Void
	{
		if (background == null) return;

		var texture = switch (state)
		{
			case ButtonState.DISABLED: _disabledState != null ? _disabledState : _upState;
			case ButtonState.DOWN: _downState != null ? _downState : _upState;
			case ButtonState.OVER: _overState != null ? _overState : _upState;
			default: _upState;
		};

		background.texture = texture;
		background.alpha = state == ButtonState.DISABLED ? _alphaWhenDisabled : 1.0;
		background.scaleX = background.scaleY = state == ButtonState.DOWN ? _scaleWhenDown : (state == ButtonState.OVER ? _scaleWhenOver : 1.0);
		contentContainer.alpha = state == ButtonState.DISABLED ? _alphaWhenDisabled : 1.0;
		contentContainer.scaleX = contentContainer.scaleY = state == ButtonState.DOWN ? _scaleWhenDown : (state == ButtonState.OVER ? _scaleWhenOver : 1.0);
		readjustSize(false);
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
		return _alphaWhenDisabled;
	}

	private function set_alphaWhenDisabled(value:Float):Float
	{
		_alphaWhenDisabled = value;
		refreshVisualState(behavior.state);
		return value;
	}

	private function get_color():Int
	{
		return background != null ? background.color : 0xFFFFFF;
	}

	private function set_color(value:Int):Int
	{
		if (background != null) background.color = value;
		return value;
	}

	private function get_disabledState():Texture
	{
		return _disabledState;
	}

	private function set_disabledState(value:Texture):Texture
	{
		_disabledState = value;
		refreshVisualState(behavior.state);
		return value;
	}

	private function get_downState():Texture
	{
		return _downState;
	}

	private function set_downState(value:Texture):Texture
	{
		_downState = value;
		refreshVisualState(behavior.state);
		return value;
	}

	private function get_enabled():Bool
	{
		return behavior.enabled;
	}

	private function set_enabled(value:Bool):Bool
	{
		behavior.enabled = value;
		interactive = value;
		refreshVisualState(behavior.state);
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

	private function get_overState():Texture
	{
		return _overState;
	}

	private function set_overState(value:Texture):Texture
	{
		_overState = value;
		refreshVisualState(behavior.state);
		return value;
	}

	private function get_overlay():DisplayObject
	{
		return _overlay;
	}

	private function set_overlay(value:DisplayObject):DisplayObject
	{
		if (_overlay == value) return value;
		if (_overlay != null) contentContainer.removeChild(_overlay);
		_overlay = value;
		if (_overlay != null) contentContainer.addChild(_overlay);
		return value;
	}

	private function get_pixelSnapping():Bool
	{
		return _pixelSnapping;
	}

	private function set_pixelSnapping(value:Bool):Bool
	{
		_pixelSnapping = value;
		if (_textField != null) _textField.pixelSnapping = value;
		return value;
	}

	private function get_gridMode():GridMode
	{
		return background != null ? background.gridMode : GridMode.None;
	}

	private function set_gridMode(value:GridMode):GridMode
	{
		if (background != null) background.gridMode = value;
		return background != null ? background.gridMode : GridMode.None;
	}

	private function get_scaleWhenDown():Float
	{
		return _scaleWhenDown;
	}

	private function set_scaleWhenDown(value:Float):Float
	{
		_scaleWhenDown = value;
		refreshVisualState(behavior.state);
		return value;
	}

	private function get_scaleWhenOver():Float
	{
		return _scaleWhenOver;
	}

	private function set_scaleWhenOver(value:Float):Float
	{
		_scaleWhenOver = value;
		refreshVisualState(behavior.state);
		return value;
	}

	private function get_state():ButtonState
	{
		return behavior.state;
	}

	private function set_state(value:ButtonState):ButtonState
	{
		behavior.state = value;
		return value;
	}

	private function get_text():String
	{
		return _text;
	}

	private function set_text(value:String):String
	{
		_text = value != null ? value : "";
		if (_text.length == 0)
		{
			if (_textField != null && label == _textField)
			{
				setLabel(null);
			}
			return _text;
		}

		var textField = ensureTextField();
		textField.text = _text;
		setLabel(textField);
		return _text;
	}

	private function get_textBounds():Rectangle
	{
		return label != null ? label.getBounds(this, _textBounds) : _textBounds.setTo(0.0, 0.0, 0.0, 0.0);
	}

	private function get_textFormat():TextFormat
	{
		return _textFormat;
	}

	private function set_textFormat(value:TextFormat):TextFormat
	{
		if (value == null) value = new TextFormat(BitmapFont.MINI, 14.0, 0xFFFFFF);
		_textFormat = value.clone();
		if (_textField != null) _textField.format = _textFormat;
		return _textFormat;
	}

	private function get_textureSmoothing():TextureSmoothing
	{
		return background != null ? background.textureSmoothing : null;
	}

	private function set_textureSmoothing(value:TextureSmoothing):TextureSmoothing
	{
		if (background != null) background.textureSmoothing = value;
		return value;
	}

	private function get_upState():Texture
	{
		return _upState;
	}

	private function set_upState(value:Texture):Texture
	{
		_upState = value;
		refreshVisualState(behavior.state);
		return value;
	}
}
