package gx.ui;

import gx.display.DisplayObject;
import gx.events.Event;

/**
 * Themeable numeric progress indicator with horizontal or vertical orientation.
 *
 * @event Event.CHANGE Dispatched when the progress value changes.
 */
class ProgressBar extends Control
{
	/** Maximum progress value. */
	public var maximum(get, set):Float;
	/** Minimum progress value. */
	public var minimum(get, set):Float;
	/** Minimum measured length of the control. */
	public var minLength:Float = 120.0;
	/** Orientation used for layout. */
	public var orientation(get, set):Orientation;
	/** Thickness of the control on its cross axis. */
	public var thickness:Float = 16.0;
	/** Factory used to create the track skin. */
	public var trackSkinFactory(get, set):Void->DisplayObject;
	/** Current progress value. */
	public var value(get, set):Float;
	/** Factory used to create the fill skin. */
	public var fillSkinFactory(get, set):Void->DisplayObject;

	private var fill:DisplayObject;
	private var fillSkinFactoryValue:Void->DisplayObject;
	private var maximumValue:Float = 1.0;
	private var minimumValue:Float = 0.0;
	private var orientationValue:Orientation;
	private var track:DisplayObject;
	private var trackSkinFactoryValue:Void->DisplayObject;
	private var valueValue:Float = 0.0;

	/**
	 * Creates a new progress bar.
	 *
	 * @param orientation The initial bar direction.
	 * @param applyThemeNow Whether the current theme should be applied immediately.
	 */
	public function new(orientation:Orientation = Orientation.HORIZONTAL, applyThemeNow:Bool = true)
	{
		super();
		interactive = false;
		interactiveChildren = false;
		orientationValue = Orientation.isValid(orientation) ? orientation : Orientation.HORIZONTAL;
		if (applyThemeNow) applyCurrentTheme();
		invalidate();
	}

	/** @inheritDoc */
	public override function dispose():Void
	{
		disposeTrack();
		disposeFill();
		super.dispose();
	}

	/** @inheritDoc */
	@:noCompletion
	@:dox(hide)
	public override function draw():Void
	{
		ensureSkins();

		var measuredLength = Math.max(minLength, thickness * 6.0);
		if (orientationValue == Orientation.VERTICAL) setMeasuredSize(thickness, measuredLength);
		else setMeasuredSize(measuredLength, thickness);

		applySkinSize(track, getActualWidth(), getActualHeight());

		var normalized = getNormalizedValue();
		if (orientationValue == Orientation.VERTICAL)
		{
			var fillHeight = getActualHeight() * normalized;
			applySkinSize(fill, getActualWidth(), fillHeight);
			if (fill != null)
			{
				fill.x = 0.0;
				fill.y = getActualHeight() - fillHeight;
				fill.visible = fillHeight > 0.0;
			}
		}
		else
		{
			var fillWidth = getActualWidth() * normalized;
			applySkinSize(fill, fillWidth, getActualHeight());
			if (fill != null)
			{
				fill.x = 0.0;
				fill.y = 0.0;
				fill.visible = fillWidth > 0.0;
			}
		}
	}

	private function ensureSkins():Void
	{
		if (track == null && trackSkinFactoryValue != null)
		{
			track = trackSkinFactoryValue();
			if (track != null)
			{
				track.interactive = false;
				addChild(track);
			}
		}

		if (fill == null && fillSkinFactoryValue != null)
		{
			fill = fillSkinFactoryValue();
			if (fill != null)
			{
				fill.interactive = false;
				addChild(fill);
			}
		}
	}

	private static function applySkinSize(display:DisplayObject, width:Float, height:Float):Void
	{
		if (display == null) return;
		var resizable:IControlSkin = Std.isOfType(display, IControlSkin) ? cast display : null;
		if (resizable != null) resizable.setSize(width, height);
		else
		{
			display.width = width;
			display.height = height;
		}
	}

	private inline function getNormalizedValue():Float
	{
		var range = maximumValue - minimumValue;
		if (range <= 0.0) return 0.0;
		return (valueValue - minimumValue) / range;
	}

	private function clampValue(value:Float):Float
	{
		if (value < minimumValue) return minimumValue;
		if (value > maximumValue) return maximumValue;
		return value;
	}

	private function setValueInternal(value:Float, dispatch:Bool):Void
	{
		var clamped = clampValue(value);
		if (valueValue == clamped)
		{
			invalidate();
			return;
		}

		valueValue = clamped;
		invalidate();
		if (dispatch) dispatchEventWith(Event.CHANGE);
	}

	private function disposeTrack():Void
	{
		if (track == null) return;
		track.removeFromParent();
		track.dispose();
		track = null;
	}

	private function disposeFill():Void
	{
		if (fill == null) return;
		fill.removeFromParent();
		fill.dispose();
		fill = null;
	}

	private function get_minimum():Float
	{
		return minimumValue;
	}

	private function set_minimum(value:Float):Float
	{
		minimumValue = value;
		if (maximumValue < minimumValue) maximumValue = minimumValue;
		setValueInternal(valueValue, false);
		return minimumValue;
	}

	private function get_maximum():Float
	{
		return maximumValue;
	}

	private function set_maximum(value:Float):Float
	{
		maximumValue = value < minimumValue ? minimumValue : value;
		setValueInternal(valueValue, false);
		return maximumValue;
	}

	private function get_value():Float
	{
		return valueValue;
	}

	private function set_value(value:Float):Float
	{
		setValueInternal(value, true);
		return valueValue;
	}

	private function get_orientation():Orientation
	{
		return orientationValue;
	}

	private function set_orientation(value:Orientation):Orientation
	{
		var resolved = Orientation.isValid(value) ? value : Orientation.HORIZONTAL;
		if (orientationValue == resolved) return resolved;
		orientationValue = resolved;
		invalidate();
		return resolved;
	}

	private function get_trackSkinFactory():Void->DisplayObject
	{
		return trackSkinFactoryValue;
	}

	private function set_trackSkinFactory(value:Void->DisplayObject):Void->DisplayObject
	{
		trackSkinFactoryValue = value;
		disposeTrack();
		invalidate();
		return value;
	}

	private function get_fillSkinFactory():Void->DisplayObject
	{
		return fillSkinFactoryValue;
	}

	private function set_fillSkinFactory(value:Void->DisplayObject):Void->DisplayObject
	{
		fillSkinFactoryValue = value;
		disposeFill();
		invalidate();
		return value;
	}
}
