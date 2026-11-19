package gx.motion.tween._internal;

import gx.motion.tween.TweenProperty;
import gx.motion.tween.Tweenable;
import gx.utils.Color;

/** One property a tween moves: where it starts, where it ends and how it blends between. */
@:dox(hide)
class TweenPropertyBinding
{
	/** A number, straight. */
	public static inline var VALUE:Int = 0;
	/** An `0xAARRGGBB` colour, per channel. */
	public static inline var COLOR:Int = 1;
	/** An angle in radians, the short way round. */
	public static inline var ANGLE:Int = 2;
	/** An angle in degrees, the short way round. */
	public static inline var ANGLE_DEGREES:Int = 3;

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

		var value = kind == VALUE ? startValue + (endValue - startValue) * ratio : blend(ratio);
		target.setTweenValue(property, roundToInt ? Math.round(value) : value);
	}

	private function blend(ratio:Float):Float
	{
		return switch (kind)
		{
			case COLOR: (Color.interpolate(Std.int(startValue), Std.int(endValue), ratio) : Int);
			case ANGLE: shortWay(startValue, endValue, ratio, Math.PI);
			case ANGLE_DEGREES: shortWay(startValue, endValue, ratio, 180.0);
			default: startValue + (endValue - startValue) * ratio;
		}
	}

	private static function shortWay(start:Float, end:Float, ratio:Float, halfTurn:Float):Float
	{
		var turn = halfTurn * 2.0;
		var delta = (end - start) % turn;
		if (delta > halfTurn) delta -= turn;
		else if (delta < -halfTurn) delta += turn;
		return start + delta * ratio;
	}
}
