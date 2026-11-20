package gx.motion.tween._internal;

import gx.motion.tween.TweenProperty;
import gx.motion.tween.Tweenable;
import gx.motion.tween.TweenBlend;

/** One property a tween moves: where it starts, where it ends and how it blends between. */
@:dox(hide)
class TweenPropertyBinding
{
	// How the property blends: TweenProperty's KIND_ values
	public static inline var VALUE:Int = TweenProperty.KIND_VALUE;
	public static inline var COLOR:Int = TweenProperty.KIND_COLOR;
	public static inline var ANGLE:Int = TweenProperty.KIND_ANGLE;
	public static inline var ANGLE_DEGREES:Int = TweenProperty.KIND_ANGLE_DEGREES;

	public var property(default, null):TweenProperty;
	public var startValue(default, null):Float = 0.0;
	public var endValue(default, null):Float = 0.0;
	public var kind(default, null):Int = VALUE;

	/** `false` until the start is read from the target, on the tween's first frame. */
	private var startKnown:Bool = false;

	public function new() {}

	public function reset(property:TweenProperty, endValue:Float, kind:Int):TweenPropertyBinding
	{
		this.property = property;
		this.endValue = endValue;
		this.kind = kind;
		startValue = 0.0;
		startKnown = false;
		return this;
	}

	public function resetFrom(property:TweenProperty, startValue:Float, endValue:Float, kind:Int):TweenPropertyBinding
	{
		reset(property, endValue, kind);
		this.startValue = startValue;
		startKnown = true;
		return this;
	}

	public inline function apply(target:Tweenable, ratio:Float, roundToInt:Bool):Void
	{
		if (!startKnown)
		{
			startValue = target.getTweenValue(property);
			startKnown = true;
		}

		var value = TweenBlend.blend(kind, startValue, endValue, ratio);
		target.setTweenValue(property, roundToInt ? Math.round(value) : value);
	}
}
