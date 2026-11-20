package gx.motion.tween;

import gx.utils.Color;

/**
 * Where a property stands between two values, by its kind: a number straight, a colour per channel, an angle the
 * short way round. Tweens and timelines blend through here, so a property blends the same whatever moves it.
 */
class TweenBlend
{
	/**
	 * @param kind One of `TweenProperty`'s `KIND_` values.
	 * @param from The value at `ratio` 0.
	 * @param to The value at `ratio` 1.
	 * @param ratio Eased progress; beyond 0..1 for curves that overshoot.
	 * @return The blended value.
	 */
	public static inline function blend(kind:Int, from:Float, to:Float, ratio:Float):Float
	{
		return kind == TweenProperty.KIND_VALUE ? from + (to - from) * ratio : blendOther(kind, from, to, ratio);
	}

	private static function blendOther(kind:Int, from:Float, to:Float, ratio:Float):Float
	{
		return switch (kind)
		{
			case TweenProperty.KIND_COLOR: (Color.interpolate(Std.int(from), Std.int(to), ratio) : Int);
			case TweenProperty.KIND_ANGLE: shortWay(from, to, ratio, Math.PI);
			case TweenProperty.KIND_ANGLE_DEGREES: shortWay(from, to, ratio, 180.0);
			default: from + (to - from) * ratio;
		}
	}

	private static function shortWay(from:Float, to:Float, ratio:Float, halfTurn:Float):Float
	{
		var turn = halfTurn * 2.0;
		var delta = (to - from) % turn;
		if (delta > halfTurn) delta -= turn;
		else if (delta < -halfTurn) delta += turn;
		return from + delta * ratio;
	}
}
