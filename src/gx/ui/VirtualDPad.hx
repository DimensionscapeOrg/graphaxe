package gx.ui;

import gx.display.DisplayObject;
import gx.display.Sprite;
import gx.events.Event;
import gx.events.Pointer;
import haxe.ds.IntMap;

/**
 * An on-screen D-pad. Its direction comes from where the thumb lies relative to the pad's centre: up, down, left or
 * right by whichever way the thumb is further from it, or none inside the dead zone. It keeps that direction while
 * the thumb is held, follows the thumb as it slides, also beyond the pad's edge, and goes back to `NONE` when the
 * thumb lifts. It follows one pointer at a time: a second finger on the pad is ignored.
 *
 * With `diagonals` on, a thumb between two directions gives both (`UP | LEFT`), in eight sectors of 45 degrees.
 *
 * Styled by the theme's `styleVirtualDPad`, or by any display objects through `skinFactory`, which can give a
 * different picture for each direction, as a pad with the pressed arm lit.
 *
 * @event Event.CHANGE Dispatched when `direction` changes.
 */
class VirtualDPad extends VirtualControl
{
	/** Size used when neither an explicit size nor a skin gives one. */
	public static inline final DEFAULT_SIZE:Float = 144.0;

	/** Where the pad points now. */
	public var direction(default, null):VirtualDPadDirection = VirtualDPadDirection.NONE;
	/** Whether a thumb between two directions gives both. Off by default: four directions. */
	public var diagonals(default, set):Bool = false;
	/** Radius of the dead zone at the centre, as a fraction of the pad's half size, from 0 to 1. */
	public var deadZone(default, set):Float = 0.2;
	/** Makes the skin shown for a direction (`NONE` when not pressed). Each direction's skin is made once. */
	public var skinFactory(get, set):VirtualDPadDirection->DisplayObject;
	/** Alpha of the whole pad while disabled. */
	public var alphaWhenDisabled:Float = 0.5;

	private var skinHost:Sprite;
	private var skinCache:IntMap<DisplayObject> = new IntMap();
	private var currentSkin:DisplayObject;
	private var skinFactoryValue:VirtualDPadDirection->DisplayObject;
	private var lastLocalX:Float = 0.0;
	private var lastLocalY:Float = 0.0;

	/**
	 * Creates a virtual D-pad.
	 *
	 * @param applyThemeNow Whether the current theme styles it. Pass `false` to style it yourself.
	 */
	public function new(applyThemeNow:Bool = true)
	{
		super(1);
		skinHost = new Sprite();
		skinHost.interactive = false;
		addChild(skinHost);
		if (!applyThemeNow) __setAutomaticTheme(false);
		if (applyThemeNow) applyCurrentTheme();
		invalidate();
	}

	/** @inheritDoc */
	public override function dispose():Void
	{
		clearSkins();
		super.dispose();
	}

	/**
	 * The direction a thumb at a local position gives, with this pad's size, dead zone and `diagonals`.
	 *
	 * @param localX X in the pad's own space.
	 * @param localY Y in the pad's own space.
	 * @return The direction.
	 */
	public function directionAt(localX:Float, localY:Float):VirtualDPadDirection
	{
		validate();
		var radius = Math.min(actualWidthValue, actualHeightValue) * 0.5;
		if (radius <= 0.0) return VirtualDPadDirection.NONE;
		var dx = localX - actualWidthValue * 0.5;
		var dy = localY - actualHeightValue * 0.5;
		var deadRadius = deadZone * radius;
		if (dx * dx + dy * dy <= deadRadius * deadRadius) return VirtualDPadDirection.NONE;

		var ax = Math.abs(dx);
		var ay = Math.abs(dy);
		var horizontal:VirtualDPadDirection = dx < 0.0 ? VirtualDPadDirection.LEFT : VirtualDPadDirection.RIGHT;
		var vertical:VirtualDPadDirection = dy < 0.0 ? VirtualDPadDirection.UP : VirtualDPadDirection.DOWN;
		if (!diagonals) return ax >= ay ? horizontal : vertical;

		// Eight sectors of 45 degrees: a component counts once it is more than tan(22.5) of the other.
		var useHorizontal = ax > ay * TAN_22_5;
		var useVertical = ay > ax * TAN_22_5;
		if (useHorizontal && useVertical) return horizontal | vertical;
		return useHorizontal ? horizontal : vertical;
	}

	private static inline final TAN_22_5:Float = 0.41421356237;

	@:noCompletion
	@:dox(hide)
	public override function draw():Void
	{
		var skin = resolveSkin(direction);
		if (currentSkin != skin)
		{
			if (currentSkin != null && currentSkin.parent == skinHost) skinHost.removeChild(currentSkin);
			currentSkin = skin;
			if (skin != null) skinHost.addChild(skin);
		}

		var measuredWidth = DEFAULT_SIZE;
		var measuredHeight = DEFAULT_SIZE;
		if (skin != null && !hasExplicitWidth() && skin.width > 0.0) measuredWidth = skin.width;
		if (skin != null && !hasExplicitHeight() && skin.height > 0.0) measuredHeight = skin.height;
		setMeasuredSize(measuredWidth, measuredHeight);
		VirtualControl.sizeSkin(skin, actualWidthValue, actualHeightValue);
		alpha = enabled ? 1.0 : alphaWhenDisabled;
	}

	private override function pointerBegan(pointer:Pointer, localX:Float, localY:Float):Void
	{
		follow(localX, localY);
	}

	private override function pointerMoved(pointer:Pointer, localX:Float, localY:Float):Void
	{
		follow(localX, localY);
	}

	private override function pointerEnded(pointer:Pointer):Void
	{
		setDirection(VirtualDPadDirection.NONE);
	}

	private override function pointersReleased():Void
	{
		setDirection(VirtualDPadDirection.NONE);
	}

	private function follow(localX:Float, localY:Float):Void
	{
		lastLocalX = localX;
		lastLocalY = localY;
		setDirection(directionAt(localX, localY));
	}

	private function setDirection(value:VirtualDPadDirection):Void
	{
		if (direction == value) return;
		direction = value;
		invalidate();
		dispatchEventWith(Event.CHANGE);
	}

	private function resolveSkin(value:VirtualDPadDirection):DisplayObject
	{
		if (skinFactoryValue == null) return null;
		var cached = skinCache.get(value);
		if (cached != null) return cached;
		cached = skinFactoryValue(value);
		if (cached != null)
		{
			cached.interactive = false;
			skinCache.set(value, cached);
		}
		return cached;
	}

	private function clearSkins():Void
	{
		VirtualControl.disposeSkins([for (skin in skinCache) skin]);
		skinCache = new IntMap();
		currentSkin = null;
	}

	private function get_skinFactory():VirtualDPadDirection->DisplayObject
	{
		return skinFactoryValue;
	}

	private function set_skinFactory(value:VirtualDPadDirection->DisplayObject):VirtualDPadDirection->DisplayObject
	{
		if (skinFactoryValue == value) return value;
		clearSkins();
		skinFactoryValue = value;
		invalidate();
		return value;
	}

	private function set_diagonals(value:Bool):Bool
	{
		if (diagonals == value) return value;
		diagonals = value;
		if (isHeld) setDirection(directionAt(lastLocalX, lastLocalY));
		return value;
	}

	private function set_deadZone(value:Float):Float
	{
		deadZone = value < 0.0 ? 0.0 : (value > 1.0 ? 1.0 : value);
		if (isHeld) setDirection(directionAt(lastLocalX, lastLocalY));
		return deadZone;
	}

	private override function set_enabled(value:Bool):Bool
	{
		var result = super.set_enabled(value);
		invalidate();
		return result;
	}
}
