package cases.motion;

import gx.motion.tween.TweenProperty;
import gx.motion.tween.Tweenable;

/** A plain object with one tweenable number, as a type of a game's own would be. */
class TestTarget implements Tweenable
{
	public static inline var VALUE:TweenProperty = TweenProperty.FIRST_CUSTOM;
	public static inline var TINT:TweenProperty = 1001;

	public var value:Float = 0.0;
	public var tint:Int = 0;

	public function new(value:Float = 0.0)
	{
		this.value = value;
	}

	public function getTweenValue(property:TweenProperty):Float
	{
		return switch (property)
		{
			case VALUE: value;
			case TINT: tint;
			default: 0.0;
		}
	}

	public function setTweenValue(property:TweenProperty, value:Float):Void
	{
		switch (property)
		{
			case VALUE: this.value = value;
			case TINT: tint = Std.int(value);
			default:
		}
	}
}
