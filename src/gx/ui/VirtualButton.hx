package gx.ui;

import gx.display.DisplayObject;
import gx.display.Sprite;
import gx.events.Event;
import gx.events.Pointer;
import gx.utils.CursorStyle;

/**
 * An on-screen game button, such as an attack button: down from the moment a pointer touches it until the last
 * pointer that began on it lifts, even if the finger slides off it meanwhile. Unlike `Button` it acts on press,
 * never cancels on a drag, and has no label or focus.
 *
 * With no skin (`skinFactory` left `null`, which needs `applyThemeNow` false so no theme gives it one) it is an
 * invisible pointer region of its size: put one over the world to make a tap there an input.
 *
 * Styled by the theme's `styleVirtualButton`, or by any display objects through `skinFactory` and `icon`.
 *
 * @event Event.CHANGE Dispatched when `isDown` changes.
 */
class VirtualButton extends VirtualControl
{
	/** Size used when neither an explicit size nor a skin gives one. */
	public static inline final DEFAULT_SIZE:Float = 64.0;

	/** Whether the button is down. */
	public var isDown(get, never):Bool;
	/** Makes the skin for a state: `ControlState.UP`, `DOWN` or `DISABLED`. Each state's skin is made once. */
	public var skinFactory(get, set):ControlState->DisplayObject;
	/** Optional display object drawn centred over the skin, such as a sword for an attack button. */
	public var icon(get, set):DisplayObject;
	/** Alpha of the whole button while disabled. */
	public var alphaWhenDisabled:Float = 0.5;

	private var skinHost:Sprite;
	private var skinCache:Map<String, DisplayObject> = new Map();
	private var currentSkin:DisplayObject;
	private var skinFactoryValue:ControlState->DisplayObject;
	private var iconValue:DisplayObject;

	/**
	 * Creates a virtual button.
	 *
	 * @param applyThemeNow Whether the current theme styles it. Pass `false` to style it yourself, or to leave it
	 * without skin as an invisible pointer region.
	 */
	public function new(applyThemeNow:Bool = true)
	{
		super(0x7FFFFFFF);
		skinHost = new Sprite();
		skinHost.interactive = false;
		addChild(skinHost);
		cursor = CursorStyle.POINTER;
		if (!applyThemeNow) __setAutomaticTheme(false);
		if (applyThemeNow) applyCurrentTheme();
		invalidate();
	}

	/** @inheritDoc */
	public override function dispose():Void
	{
		clearSkins();
		if (iconValue != null && iconValue.parent != null) iconValue.removeFromParent();
		super.dispose();
	}

	@:noCompletion
	@:dox(hide)
	public override function draw():Void
	{
		var skin = resolveSkin(!enabled ? ControlState.DISABLED : (isDown ? ControlState.DOWN : ControlState.UP));
		if (currentSkin != skin)
		{
			if (currentSkin != null && currentSkin.parent == skinHost) skinHost.removeChild(currentSkin);
			currentSkin = skin;
			if (skin != null) skinHost.addChildAt(skin, 0);
		}

		var measuredWidth = DEFAULT_SIZE;
		var measuredHeight = DEFAULT_SIZE;
		if (skin != null && !hasExplicitWidth() && skin.width > 0.0) measuredWidth = skin.width;
		if (skin != null && !hasExplicitHeight() && skin.height > 0.0) measuredHeight = skin.height;
		setMeasuredSize(measuredWidth, measuredHeight);

		var width = actualWidthValue;
		var height = actualHeightValue;
		VirtualControl.sizeSkin(skin, width, height);
		if (iconValue != null)
		{
			iconValue.x = (width - iconValue.width) * 0.5;
			iconValue.y = (height - iconValue.height) * 0.5;
		}
		alpha = enabled ? 1.0 : alphaWhenDisabled;
	}

	private override function pointerBegan(pointer:Pointer, localX:Float, localY:Float):Void
	{
		if (heldIds.length == 1) changed();
	}

	private override function pointerEnded(pointer:Pointer):Void
	{
		if (heldIds.length == 0) changed();
	}

	private override function pointersReleased():Void
	{
		changed();
	}

	private function changed():Void
	{
		invalidate();
		dispatchEventWith(Event.CHANGE);
	}

	private function resolveSkin(state:ControlState):DisplayObject
	{
		if (skinFactoryValue == null) return null;
		var key = Std.string(state);
		var cached = skinCache.get(key);
		if (cached != null) return cached;
		cached = skinFactoryValue(state);
		if (cached != null)
		{
			cached.interactive = false;
			skinCache.set(key, cached);
		}
		return cached;
	}

	private function clearSkins():Void
	{
		VirtualControl.disposeSkins([for (skin in skinCache) skin]);
		skinCache = new Map();
		currentSkin = null;
	}

	private function get_isDown():Bool
	{
		return heldIds.length > 0;
	}

	private function get_skinFactory():ControlState->DisplayObject
	{
		return skinFactoryValue;
	}

	private function set_skinFactory(value:ControlState->DisplayObject):ControlState->DisplayObject
	{
		if (skinFactoryValue == value) return value;
		clearSkins();
		skinFactoryValue = value;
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
		if (iconValue != null && iconValue.parent == this) removeChild(iconValue);
		iconValue = value;
		if (value != null)
		{
			value.interactive = false;
			addChild(value);
		}
		invalidate();
		return value;
	}

	private override function set_enabled(value:Bool):Bool
	{
		var result = super.set_enabled(value);
		invalidate();
		return result;
	}
}
