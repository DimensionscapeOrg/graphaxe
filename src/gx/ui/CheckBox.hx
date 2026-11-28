package gx.ui;

import gx.display.DisplayObject;

/**
 * Toggle button with a selectable indicator.
 */
class CheckBox extends Button
{
	/** Factory used to create per-state indicator displays. */
	public var indicatorFactory(get, set):ControlState->DisplayObject;

	private var indicatorCache:Map<String, DisplayObject> = new Map();
	private var indicatorFactoryValue:ControlState->DisplayObject;

	/**
	 * Creates a checkbox.
	 *
	 * @param text Initial label text.
	 */
	public function new(text:String = "")
	{
		super(text, false);
		// The theme was only held back until the checkbox was made, not for good.
		__setAutomaticTheme(true);
		toggle = true;
		contentAlign = gx.utils.Align.LEFT;
		applyCurrentTheme();
		invalidate();
	}

	/** Disposes cached indicator skins. */
	public override function dispose():Void
	{
		clearIndicatorCache();
		super.dispose();
	}

	@:noCompletion
	@:dox(hide)
	public override function resolveIconForState(state:ControlState):DisplayObject
	{
		var key = Std.string(state);
		var cached = indicatorCache.get(key);
		if (cached != null) return cached;
		if (indicatorFactoryValue == null) return super.resolveIconForState(state);
		cached = indicatorFactoryValue(state);
		if (cached != null)
		{
			cached.interactive = false;
			indicatorCache.set(key, cached);
		}
		return cached;
	}

	private function clearIndicatorCache():Void
	{
		for (indicator in indicatorCache)
		{
			if (indicator.parent != null) indicator.removeFromParent();
			indicator.dispose();
		}
		indicatorCache = new Map();
	}

	private function get_indicatorFactory():ControlState->DisplayObject
	{
		return indicatorFactoryValue;
	}

	private function set_indicatorFactory(value:ControlState->DisplayObject):ControlState->DisplayObject
	{
		if (indicatorFactoryValue == value) return value;
		indicatorFactoryValue = value;
		clearIndicatorCache();
		invalidate();
		return value;
	}
}
