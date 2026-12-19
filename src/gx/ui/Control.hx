package gx.ui;

import gx.display.DisplayObject;
import gx.display.DisplayObjectContainer;
import gx.display.IFocusable;
import gx.display.Sprite;
import gx.errors.StateError;
import gx.events.Event;
import gx.events.FocusEvent;
import gx.math.Rectangle;
import gx.runtime.GraphaxeRuntime;

/**
 * Base class for Graphaxe UI controls with measurement, validation, theming, and focus support.
 */
class Control extends Sprite implements IFocusable
{
	#if debug
	private static inline final MAX_VALIDATION_PASSES:Int = 100;
	#end

	/** Whether the control is enabled for interaction. */
	public var enabled(get, set):Bool;
	public var focusable(get, set):Bool;
	/** Whether the control currently owns focus. */
	public var isFocused(get, never):Bool;
	/** Optional explicit theme override for this control subtree. */
	public var theme(get, set):Theme;
	/** Optional named variant. Changing it reapplies the resolved theme. */
	public var styleName(get, set):String;

	private var actualHeightValue:Float = 0.0;
	private var actualWidthValue:Float = 0.0;
	private var appliedThemeValue:Theme = null;
	private var automaticThemeValue:Bool = true;
	private var drawnRuntime:GraphaxeRuntime = null;
	private var boundsHelper:Rectangle = new Rectangle();
	private var enabledValue:Bool = true;
	private var explicitHeightValue:Null<Float> = null;
	private var explicitWidthValue:Null<Float> = null;
	private var focusableValue:Bool = false;
	private var invalid:Bool = true;
	private var isFocusedValue:Bool = false;
	private var measuredHeightValue:Float = 0.0;
	private var measuredWidthValue:Float = 0.0;
	private var styleNameValue:String = null;
	private var themeValue:Theme = null;
	private var validating:Bool = false;
	private var applyingTheme:Bool = false;

	/** Creates a control and wires its lifecycle listeners. */
	public function new()
	{
		super();
		addEventListener(Event.ADDED_TO_STAGE, onAddedToStage);
		addEventListener(FocusEvent.FOCUS_IN, onFocusIn);
		addEventListener(FocusEvent.FOCUS_OUT, onFocusOut);
		addEventListener(Event.REMOVED_FROM_STAGE, onRemovedFromStage);
	}

	/** Removes lifecycle listeners and disposes the control. */
	public override function dispose():Void
	{
		removeEventListener(Event.ADDED_TO_STAGE, onAddedToStage);
		removeEventListener(FocusEvent.FOCUS_IN, onFocusIn);
		removeEventListener(FocusEvent.FOCUS_OUT, onFocusOut);
		removeEventListener(Event.REMOVED_FROM_STAGE, onRemovedFromStage);
		super.dispose();
	}

	/** Applies the currently resolved theme immediately. */
	public function applyCurrentTheme():Void
	{
		applyResolvedTheme(resolveCurrentTheme());
	}

	/** Returns the resolved theme after local override, ancestor override, and runtime fallback. */
	public function getCurrentTheme():Theme
	{
		return resolveCurrentTheme();
	}

	/** Marks the control invalid and schedules validation. */
	public function invalidate():Void
	{
		invalid = true;
		if (stage != null && !validating) validate();
	}

	/** Clears explicit width and height so the control can remeasure itself. */
	public function resetSize():Void
	{
		explicitWidthValue = null;
		explicitHeightValue = null;
		invalidate();
	}

	/**
	 * Sets explicit width and height.
	 *
	 * @param width Explicit width.
	 * @param height Explicit height.
	 */
	public function setSize(width:Float, height:Float):Void
	{
		explicitWidthValue = width;
		explicitHeightValue = height;
		invalidate();
	}

	/** Validates the control until no further invalidation remains. */
	public function validate():Void
	{
		if (validating || applyingTheme) return;
		if (!invalid) return;

		validating = true;
		try
		{
			#if debug
			var validationPasses = 0;
			#end
			while (invalid)
			{
				#if debug
				validationPasses++;
				if (validationPasses > MAX_VALIDATION_PASSES)
				{
					throw new StateError("Control validation did not stabilize after " + MAX_VALIDATION_PASSES + " passes: " + getValidationDebugName());
				}
				#end
				invalid = false;
				draw();
			}
			validating = false;
		}
		catch (error:Dynamic)
		{
			validating = false;
			throw error;
		}
	}

	@:noCompletion
	@:dox(hide)
	public function draw():Void
	{
		setMeasuredSize(0.0, 0.0);
	}

	private function getValidationDebugName():String
	{
		var typeName = Type.getClassName(Type.getClass(this));
		return typeName != null ? typeName : Std.string(this);
	}

	@:noCompletion
	@:dox(hide)
	public function setMeasuredSize(width:Float, height:Float):Void
	{
		measuredWidthValue = width;
		measuredHeightValue = height;
		actualWidthValue = explicitWidthValue != null ? explicitWidthValue : measuredWidthValue;
		actualHeightValue = explicitHeightValue != null ? explicitHeightValue : measuredHeightValue;
	}

	/** @return Whether an explicit width has been set. */
	public inline function hasExplicitWidth():Bool
	{
		return explicitWidthValue != null;
	}

	/** @return Whether an explicit height has been set. */
	public inline function hasExplicitHeight():Bool
	{
		return explicitHeightValue != null;
	}

	/** @return Explicit width, or `null` when width is measured. */
	public inline function getExplicitWidth():Null<Float>
	{
		return explicitWidthValue;
	}

	/** @return Explicit height, or `null` when height is measured. */
	public inline function getExplicitHeight():Null<Float>
	{
		return explicitHeightValue;
	}

	/** @return Validated actual control width. */
	public inline function getActualWidth():Float
	{
		validate();
		return actualWidthValue;
	}

	/** @return Validated actual control height. */
	public inline function getActualHeight():Float
	{
		validate();
		return actualHeightValue;
	}

	/** @return Whether the control can currently receive focus. */
	public function canReceiveFocus():Bool
	{
		return focusableValue && enabledValue;
	}

	public override function getLocalBounds(?out:Rectangle):Rectangle
	{
		if (out == null) out = new Rectangle();
		validate();
		return out.setTo(0.0, 0.0, actualWidthValue, actualHeightValue);
	}

	public override function getLocalBoundsWidth():Float
	{
		validate();
		return actualWidthValue;
	}

	public override function getLocalBoundsHeight():Float
	{
		validate();
		return actualHeightValue;
	}

	public override function hitTest(stageX:Float, stageY:Float):DisplayObject
	{
		if (!visible || !interactive) return null;
		validate();
		return super.hitTest(stageX, stageY);
	}

	@:noCompletion
	@:dox(hide)
	public override function __hitTestLocal(localX:Float, localY:Float):DisplayObject
	{
		if (!__passesHitTestMaskAndClip(localX, localY)) return null;
		validate();
		var childTarget = super.__hitTestLocal(localX, localY);
		if (childTarget != null) return childTarget;
		return boundsHelper.setTo(0.0, 0.0, actualWidthValue, actualHeightValue).contains(localX, localY) ? this : null;
	}

	private function onAddedToStage(_):Void
	{
		__refreshCurrentTheme();
		// What a control draws with may belong to the window it was in.
		if (drawnRuntime != runtime)
		{
			drawnRuntime = runtime;
			invalid = true;
		}
		validate();
	}

	private function onFocusIn(_):Void
	{
		if (isFocusedValue) return;
		isFocusedValue = true;
		invalidate();
	}

	private function onFocusOut(_):Void
	{
		if (!isFocusedValue) return;
		isFocusedValue = false;
		invalidate();
	}

	private function onRemovedFromStage(_):Void
	{
		if (stage != null && stage.focus == this)
		{
			stage.focus = null;
		}
		isFocusedValue = false;
	}

	private function get_enabled():Bool
	{
		return enabledValue;
	}

	private function set_enabled(value:Bool):Bool
	{
		if (enabledValue == value) return value;
		enabledValue = value;
		interactive = value;
		if (!value && stage != null && stage.focus == this) stage.focus = null;
		invalidate();
		return value;
	}

	private function get_focusable():Bool
	{
		return focusableValue;
	}

	private function set_focusable(value:Bool):Bool
	{
		if (focusableValue == value) return value;
		focusableValue = value;
		if (!value && stage != null && stage.focus == this) stage.focus = null;
		invalidate();
		return value;
	}

	private function get_isFocused():Bool
	{
		return isFocusedValue;
	}

	private function get_theme():Theme
	{
		return themeValue;
	}

	private function set_theme(value:Theme):Theme
	{
		if (themeValue == value) return value;
		themeValue = value;
		refreshThemeBranch();
		return value;
	}

	private function get_styleName():String
	{
		return styleNameValue;
	}

	private function set_styleName(value:String):String
	{
		if (styleNameValue == value) return value;
		styleNameValue = value;
		__refreshCurrentTheme(true);
		if (!automaticThemeValue || resolveCurrentTheme() == null) invalidate();
		return value;
	}

	private override function get_width():Float
	{
		validate();
		return actualWidthValue;
	}

	private override function set_width(value:Float):Float
	{
		explicitWidthValue = value;
		invalidate();
		return value;
	}

	private override function get_height():Float
	{
		validate();
		return actualHeightValue;
	}

	private override function set_height(value:Float):Float
	{
		explicitHeightValue = value;
		invalidate();
		return value;
	}

	@:allow(gx.runtime.GraphaxeRuntime)
	private function __refreshCurrentTheme(force:Bool = false):Void
	{
		if (!automaticThemeValue) return;
		var theme = resolveCurrentTheme();
		if (theme == null || (!force && appliedThemeValue == theme)) return;
		applyResolvedTheme(theme);
	}

	@:allow(gx.ui)
	@:allow(gx.tests.SmokeTheme)
	private inline function __setAutomaticTheme(value:Bool):Void
	{
		automaticThemeValue = value;
	}

	@:allow(gx.ui)
	private inline function __getAutomaticTheme():Bool
	{
		return automaticThemeValue;
	}

	private function resolveCurrentTheme():Theme
	{
		if (themeValue != null) return themeValue;

		var current = parent;
		while (current != null)
		{
			var control:Control = Std.downcast(current, Control);
			if (control != null && control.theme != null)
			{
				return control.theme;
			}
			current = current.parent;
		}

		return runtime != null && runtime.theme != null ? runtime.theme : Theme.current;
	}

	private inline function applyResolvedTheme(theme:Theme):Void
	{
		if (theme == null || applyingTheme) return;
		applyingTheme = true;
		try
		{
			theme.apply(this);
		}
		catch (error:Dynamic)
		{
			applyingTheme = false;
			throw error;
		}
		applyingTheme = false;
		appliedThemeValue = theme;
		invalidate();
	}

	private function refreshThemeBranch():Void
	{
		refreshThemeBranchRecursive(this);
	}

	/** Applies the theme anew to every control from `target` down, those included that a container keeps for itself. */
	@:allow(gx.runtime.GraphaxeRuntime)
	private static function refreshThemeBranchRecursive(target:DisplayObject):Void
	{
		if (target == null) return;

		var control:Control = Std.downcast(target, Control);
		if (control != null)
		{
			control.__refreshCurrentTheme(true);
		}

		var container:DisplayObjectContainer = Std.downcast(target, DisplayObjectContainer);
		if (container == null) return;
		// Not by `getChildAt`: a scroll container's names what it scrolls, and not its bars
		var children = container.children, index = 0;
		while (index < children.length) refreshThemeBranchRecursive(children[index++]);
	}
}
