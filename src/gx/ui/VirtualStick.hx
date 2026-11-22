package gx.ui;

import gx.display.DisplayObject;
import gx.display.Sprite;
import gx.events.Event;
import gx.events.Pointer;

/**
 * An on-screen analog stick. Its value, `axisX` and `axisY` from -1 to 1 (down and right positive, as on screen and
 * as a gamepad stick reports), is the thumb's offset from the stick's centre divided by `radius`, limited to the
 * unit circle, with a dead zone at the centre that is cut out and the rest rescaled so values still reach 1. The knob
 * follows the thumb within the radius. It follows one pointer at a time and goes back to the centre when it lifts.
 *
 * With `floating` on, the centre moves to where the thumb lands, so the stick works wherever the thumb comes down
 * on it.
 *
 * Styled by the theme's `styleVirtualStick`, or by any display objects through `baseSkinFactory` and
 * `knobSkinFactory`.
 *
 * @event Event.CHANGE Dispatched when `axisX` or `axisY` changes.
 */
class VirtualStick extends VirtualControl
{
	/** Size used when neither an explicit size nor a skin gives one. */
	public static inline final DEFAULT_SIZE:Float = 144.0;

	/** Horizontal value, -1 (left) to 1 (right). */
	public var axisX(default, null):Float = 0.0;
	/** Vertical value, -1 (up) to 1 (down). */
	public var axisY(default, null):Float = 0.0;
	/** Distance from the centre, in local units, at which the value reaches 1. Defaults to the space the knob has. */
	public var radius(get, set):Float;
	/** Radius of the dead zone at the centre, as a fraction of `radius`, from 0 to 1. */
	public var deadZone(default, set):Float = 0.15;
	/** Whether the centre moves to where the thumb lands. */
	public var floating:Bool = false;
	/** Diameter of the knob. */
	public var knobSize(default, set):Float = 64.0;
	/** Makes the base: the ring the knob moves in. Made once. */
	public var baseSkinFactory(get, set):Void->DisplayObject;
	/** Makes the knob's skin for a state: `ControlState.UP`, `DOWN` or `DISABLED`. Each state's skin is made once. */
	public var knobSkinFactory(get, set):ControlState->DisplayObject;
	/** Alpha of the whole stick while disabled. */
	public var alphaWhenDisabled:Float = 0.5;

	private var baseHost:Sprite;
	private var knobHost:Sprite;
	private var baseSkin:DisplayObject;
	private var knobSkin:DisplayObject;
	private var knobSkinCache:Map<String, DisplayObject> = new Map();
	private var baseSkinFactoryValue:Void->DisplayObject;
	private var knobSkinFactoryValue:ControlState->DisplayObject;
	private var radiusValue:Null<Float> = null;
	private var originX:Float = 0.0;
	private var originY:Float = 0.0;
	private var knobOffsetX:Float = 0.0;
	private var knobOffsetY:Float = 0.0;
	private var lastLocalX:Float = 0.0;
	private var lastLocalY:Float = 0.0;

	/**
	 * Creates a virtual stick.
	 *
	 * @param applyThemeNow Whether the current theme styles it. Pass `false` to style it yourself.
	 */
	public function new(applyThemeNow:Bool = true)
	{
		super(1);
		baseHost = new Sprite();
		baseHost.interactive = false;
		addChild(baseHost);
		knobHost = new Sprite();
		knobHost.interactive = false;
		addChild(knobHost);
		if (!applyThemeNow) __setAutomaticTheme(false);
		if (applyThemeNow) applyCurrentTheme();
		invalidate();
	}

	/** @inheritDoc */
	public override function dispose():Void
	{
		clearKnobSkins();
		clearBaseSkin();
		super.dispose();
	}

	@:noCompletion
	@:dox(hide)
	public override function draw():Void
	{
		if (baseSkin == null && baseSkinFactoryValue != null)
		{
			baseSkin = baseSkinFactoryValue();
			if (baseSkin != null)
			{
				baseSkin.interactive = false;
				baseHost.addChild(baseSkin);
			}
		}
		var knob = resolveKnobSkin(!enabled ? ControlState.DISABLED : (isHeld ? ControlState.DOWN : ControlState.UP));
		if (knobSkin != knob)
		{
			if (knobSkin != null && knobSkin.parent == knobHost) knobHost.removeChild(knobSkin);
			knobSkin = knob;
			if (knob != null) knobHost.addChild(knob);
		}

		var measuredWidth = DEFAULT_SIZE;
		var measuredHeight = DEFAULT_SIZE;
		if (baseSkin != null && !hasExplicitWidth() && baseSkin.width > 0.0) measuredWidth = baseSkin.width;
		if (baseSkin != null && !hasExplicitHeight() && baseSkin.height > 0.0) measuredHeight = baseSkin.height;
		setMeasuredSize(measuredWidth, measuredHeight);

		var width = actualWidthValue;
		var height = actualHeightValue;
		if (!isHeld || !floating)
		{
			originX = width * 0.5;
			originY = height * 0.5;
		}
		VirtualControl.sizeSkin(baseSkin, width, height);
		if (baseSkin != null)
		{
			// A floating stick's base goes where the thumb landed.
			baseSkin.x = originX - width * 0.5;
			baseSkin.y = originY - height * 0.5;
		}
		VirtualControl.sizeSkin(knobSkin, knobSize, knobSize);
		if (knobSkin != null)
		{
			knobSkin.x = originX + knobOffsetX - knobSize * 0.5;
			knobSkin.y = originY + knobOffsetY - knobSize * 0.5;
		}
		alpha = enabled ? 1.0 : alphaWhenDisabled;
	}

	private override function pointerBegan(pointer:Pointer, localX:Float, localY:Float):Void
	{
		validate();
		if (floating)
		{
			originX = localX;
			originY = localY;
		}
		else
		{
			originX = actualWidthValue * 0.5;
			originY = actualHeightValue * 0.5;
		}
		follow(localX, localY);
		invalidate();
	}

	private override function pointerMoved(pointer:Pointer, localX:Float, localY:Float):Void
	{
		follow(localX, localY);
	}

	private override function pointerEnded(pointer:Pointer):Void
	{
		recentre();
	}

	private override function pointersReleased():Void
	{
		recentre();
	}

	private function recentre():Void
	{
		knobOffsetX = 0.0;
		knobOffsetY = 0.0;
		setAxes(0.0, 0.0);
		invalidate();
	}

	private function follow(localX:Float, localY:Float):Void
	{
		lastLocalX = localX;
		lastLocalY = localY;
		var limit = get_radius();
		var dx = localX - originX;
		var dy = localY - originY;
		var distance = Math.sqrt(dx * dx + dy * dy);
		if (limit <= 0.0 || distance <= 0.0)
		{
			knobOffsetX = 0.0;
			knobOffsetY = 0.0;
			setAxes(0.0, 0.0);
			invalidate();
			return;
		}
		var clamped = distance > limit ? limit : distance;
		knobOffsetX = dx / distance * clamped;
		knobOffsetY = dy / distance * clamped;

		var magnitude = clamped / limit;
		var scaled = magnitude <= deadZone ? 0.0 : (deadZone >= 1.0 ? 0.0 : (magnitude - deadZone) / (1.0 - deadZone));
		setAxes(dx / distance * scaled, dy / distance * scaled);
		invalidate();
	}

	private function setAxes(x:Float, y:Float):Void
	{
		if (axisX == x && axisY == y) return;
		axisX = x;
		axisY = y;
		dispatchEventWith(Event.CHANGE);
	}

	private function resolveKnobSkin(state:ControlState):DisplayObject
	{
		if (knobSkinFactoryValue == null) return null;
		var key = Std.string(state);
		var cached = knobSkinCache.get(key);
		if (cached != null) return cached;
		cached = knobSkinFactoryValue(state);
		if (cached != null)
		{
			cached.interactive = false;
			knobSkinCache.set(key, cached);
		}
		return cached;
	}

	private function clearKnobSkins():Void
	{
		VirtualControl.disposeSkins([for (skin in knobSkinCache) skin]);
		knobSkinCache = new Map();
		knobSkin = null;
	}

	private function clearBaseSkin():Void
	{
		if (baseSkin == null) return;
		VirtualControl.disposeSkins([baseSkin]);
		baseSkin = null;
	}

	private function get_radius():Float
	{
		if (radiusValue != null) return radiusValue;
		validate();
		var room = Math.min(actualWidthValue, actualHeightValue) * 0.5 - knobSize * 0.5;
		return room > 1.0 ? room : Math.min(actualWidthValue, actualHeightValue) * 0.5;
	}

	private function set_radius(value:Float):Float
	{
		radiusValue = value;
		if (isHeld) follow(lastLocalX, lastLocalY);
		return value;
	}

	private function set_deadZone(value:Float):Float
	{
		deadZone = value < 0.0 ? 0.0 : (value > 1.0 ? 1.0 : value);
		if (isHeld) follow(lastLocalX, lastLocalY);
		return deadZone;
	}

	private function set_knobSize(value:Float):Float
	{
		knobSize = value;
		invalidate();
		return value;
	}

	private function get_baseSkinFactory():Void->DisplayObject
	{
		return baseSkinFactoryValue;
	}

	private function set_baseSkinFactory(value:Void->DisplayObject):Void->DisplayObject
	{
		if (baseSkinFactoryValue == value) return value;
		clearBaseSkin();
		baseSkinFactoryValue = value;
		invalidate();
		return value;
	}

	private function get_knobSkinFactory():ControlState->DisplayObject
	{
		return knobSkinFactoryValue;
	}

	private function set_knobSkinFactory(value:ControlState->DisplayObject):ControlState->DisplayObject
	{
		if (knobSkinFactoryValue == value) return value;
		clearKnobSkins();
		knobSkinFactoryValue = value;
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
