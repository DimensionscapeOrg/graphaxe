package gx.motion.tween;

/**
 * A built-in easing curve, by number.
 *
 * An `Ease` is evaluated by {@link Ease.apply}, one switch, so a tween that eases by `Ease` calls no function value.
 * On hxcpp, calling a `Float->Float` function value boxes its argument and result, which costs an allocation and
 * about 15 ns per call; an `Ease` costs neither. {@link Transitions} names every `Ease`, Starling's names
 * (`easeOut`, `easeInOutBack`) and Flixel's (`quadOut`, `expoInOut`, `elasticOut`) alike; names whose formulas are
 * the same share one number.
 */
enum abstract Ease(Int) to Int
{
	/** Not a built-in curve: the tween calls its function value. */
	var CUSTOM = -1;

	var LINEAR = 0;

	// Starling's curves: cubic, back and bounce are also Flixel's cube, back and bounce.
	var EASE_IN = 1;
	var EASE_OUT = 2;
	var EASE_IN_OUT = 3;
	var EASE_OUT_IN = 4;
	var EASE_IN_BACK = 5;
	var EASE_OUT_BACK = 6;
	var EASE_IN_OUT_BACK = 7;
	var EASE_OUT_IN_BACK = 8;
	var EASE_IN_ELASTIC = 9;
	var EASE_OUT_ELASTIC = 10;
	var EASE_IN_OUT_ELASTIC = 11;
	var EASE_OUT_IN_ELASTIC = 12;
	var EASE_IN_BOUNCE = 13;
	var EASE_OUT_BOUNCE = 14;
	var EASE_IN_OUT_BOUNCE = 15;
	var EASE_OUT_IN_BOUNCE = 16;

	// Flixel's spellings of the same curves.
	var CUBE_IN = 1;
	var CUBE_OUT = 2;
	var CUBE_IN_OUT = 3;
	var BACK_IN = 5;
	var BACK_OUT = 6;
	var BACK_IN_OUT = 7;
	var BOUNCE_IN = 13;
	var BOUNCE_OUT = 14;
	var BOUNCE_IN_OUT = 15;

	// Flixel's curves (FlxEase) that Starling has no formula for.
	var QUAD_IN = 17;
	var QUAD_OUT = 18;
	var QUAD_IN_OUT = 19;
	var QUART_IN = 20;
	var QUART_OUT = 21;
	var QUART_IN_OUT = 22;
	var QUINT_IN = 23;
	var QUINT_OUT = 24;
	var QUINT_IN_OUT = 25;
	var SMOOTH_STEP_IN = 26;
	var SMOOTH_STEP_OUT = 27;
	var SMOOTH_STEP_IN_OUT = 28;
	var SMOOTHER_STEP_IN = 29;
	var SMOOTHER_STEP_OUT = 30;
	var SMOOTHER_STEP_IN_OUT = 31;
	var SINE_IN = 32;
	var SINE_OUT = 33;
	var SINE_IN_OUT = 34;
	var CIRC_IN = 35;
	var CIRC_OUT = 36;
	var CIRC_IN_OUT = 37;
	var EXPO_IN = 38;
	var EXPO_OUT = 39;
	var EXPO_IN_OUT = 40;
	/** Flixel's elastic: period 0.4, where Starling's is 0.3. */
	var ELASTIC_IN = 41;
	var ELASTIC_OUT = 42;
	var ELASTIC_IN_OUT = 43;

	/** No curve: the start value until the end, then the end value. A timeline key that holds until the next: a cut. */
	var HOLD = 44;

	/** One past the last built-in curve. */
	@:noCompletion var COUNT = 45;

	private static inline var HALF_PI:Float = 1.5707963267948966;
	private static inline var TWO_PI:Float = 6.283185307179586;

	/** Every curve's function value, made once, for code that asks for `Float->Float`. */
	private static var functions:Array<Float->Float>;

	/**
	 * The curve's value at `ratio`.
	 *
	 * @param ease The curve; `CUSTOM` and unknown numbers are linear.
	 * @param ratio Linear progress, `0..1`.
	 * @return Eased progress.
	 */
	public static function apply(ease:Ease, ratio:Float):Float
	{
		var t = ratio;
		return switch (ease)
		{
			case EASE_IN: t * t * t;
			case EASE_OUT: cubicOut(t);
			case EASE_IN_OUT: t < 0.5 ? 4.0 * t * t * t : cubicOut(t * 2.0 - 1.0) * 0.5 + 0.5;
			case EASE_OUT_IN: t < 0.5 ? cubicOut(t * 2.0) * 0.5 : 0.5 * cube(t * 2.0 - 1.0) + 0.5;
			case EASE_IN_BACK: backIn(t);
			case EASE_OUT_BACK: backOut(t);
			case EASE_IN_OUT_BACK: t < 0.5 ? 0.5 * backIn(t * 2.0) : 0.5 * backOut(t * 2.0 - 1.0) + 0.5;
			case EASE_OUT_IN_BACK: t < 0.5 ? 0.5 * backOut(t * 2.0) : 0.5 * backIn(t * 2.0 - 1.0) + 0.5;
			case EASE_IN_ELASTIC: starlingElasticIn(t);
			case EASE_OUT_ELASTIC: starlingElasticOut(t);
			case EASE_IN_OUT_ELASTIC: t < 0.5 ? 0.5 * starlingElasticIn(t * 2.0) : 0.5 * starlingElasticOut(t * 2.0 - 1.0) + 0.5;
			case EASE_OUT_IN_ELASTIC: t < 0.5 ? 0.5 * starlingElasticOut(t * 2.0) : 0.5 * starlingElasticIn(t * 2.0 - 1.0) + 0.5;
			case EASE_IN_BOUNCE: 1.0 - bounceOut(1.0 - t);
			case EASE_OUT_BOUNCE: bounceOut(t);
			case EASE_IN_OUT_BOUNCE: t < 0.5 ? 0.5 * (1.0 - bounceOut(1.0 - t * 2.0)) : 0.5 * bounceOut(t * 2.0 - 1.0) + 0.5;
			case EASE_OUT_IN_BOUNCE: t < 0.5 ? 0.5 * bounceOut(t * 2.0) : 0.5 * (1.0 - bounceOut(2.0 - t * 2.0)) + 0.5;
			case QUAD_IN: t * t;
			case QUAD_OUT: -t * (t - 2.0);
			case QUAD_IN_OUT: t <= 0.5 ? t * t * 2.0 : 1.0 - (t - 1.0) * (t - 1.0) * 2.0;
			case QUART_IN: t * t * t * t;
			case QUART_OUT:
				var u = t - 1.0;
				1.0 - u * u * u * u;
			case QUART_IN_OUT:
				if (t <= 0.5) t * t * t * t * 8.0 else
				{
					var u = t * 2.0 - 2.0;
					(1.0 - u * u * u * u) / 2.0 + 0.5;
				}
			case QUINT_IN: t * t * t * t * t;
			case QUINT_OUT:
				var u = t - 1.0;
				u * u * u * u * u + 1.0;
			case QUINT_IN_OUT:
				var u = t * 2.0;
				if (u < 1.0) u * u * u * u * u / 2.0 else
				{
					u -= 2.0;
					(u * u * u * u * u + 2.0) / 2.0;
				}
			case SMOOTH_STEP_IN: 2.0 * smoothStep(t / 2.0);
			case SMOOTH_STEP_OUT: 2.0 * smoothStep(t / 2.0 + 0.5) - 1.0;
			case SMOOTH_STEP_IN_OUT: smoothStep(t);
			case SMOOTHER_STEP_IN: 2.0 * smootherStep(t / 2.0);
			case SMOOTHER_STEP_OUT: 2.0 * smootherStep(t / 2.0 + 0.5) - 1.0;
			case SMOOTHER_STEP_IN_OUT: smootherStep(t);
			case SINE_IN: 1.0 - Math.cos(HALF_PI * t);
			case SINE_OUT: Math.sin(HALF_PI * t);
			case SINE_IN_OUT: -Math.cos(Math.PI * t) / 2.0 + 0.5;
			case CIRC_IN: 1.0 - Math.sqrt(1.0 - t * t);
			case CIRC_OUT: Math.sqrt(1.0 - (t - 1.0) * (t - 1.0));
			case CIRC_IN_OUT:
				t <= 0.5 ? (Math.sqrt(1.0 - t * t * 4.0) - 1.0) / -2.0 : (Math.sqrt(1.0 - (t * 2.0 - 2.0) * (t * 2.0 - 2.0)) + 1.0) / 2.0;
			case EXPO_IN: Math.pow(2.0, 10.0 * (t - 1.0));
			case EXPO_OUT: 1.0 - Math.pow(2.0, -10.0 * t);
			case EXPO_IN_OUT:
				t < 0.5 ? Math.pow(2.0, 10.0 * (t * 2.0 - 1.0)) / 2.0 : (2.0 - Math.pow(2.0, -10.0 * (t * 2.0 - 1.0))) / 2.0;
			case ELASTIC_IN:
				var u = t - 1.0;
				-(Math.pow(2.0, 10.0 * u) * Math.sin((u - 0.1) * TWO_PI / 0.4));
			case ELASTIC_OUT: Math.pow(2.0, -10.0 * t) * Math.sin((t - 0.1) * TWO_PI / 0.4) + 1.0;
			case HOLD: t >= 1.0 ? 1.0 : 0.0;
			case ELASTIC_IN_OUT:
				var u = t - 0.5;
				if (t < 0.5) -0.5 * (Math.pow(2.0, 10.0 * u) * Math.sin((u - 0.1) * TWO_PI / 0.4)) else
					Math.pow(2.0, -10.0 * u) * Math.sin((u - 0.1) * TWO_PI / 0.4) * 0.5 + 1.0;
			default: t;
		}
	}

	/**
	 * The curve as a function value, made once per curve. Calling it boxes on hxcpp: ease by `Ease` where speed counts.
	 *
	 * @param ease The curve.
	 * @return Its function; linear for `CUSTOM` and unknown numbers.
	 */
	public static function toFunction(ease:Ease):Float->Float
	{
		if (functions == null)
		{
			functions = [];
			for (index in 0...(COUNT : Int))
			{
				var curve:Ease = cast index;
				functions.push(ratio -> apply(curve, ratio));
			}
		}

		var index:Int = ease;
		return index >= 0 && index < (COUNT : Int) ? functions[index] : functions[0];
	}

	private static inline function cube(t:Float):Float
	{
		return t * t * t;
	}

	private static inline function cubicOut(t:Float):Float
	{
		var u = t - 1.0;
		return u * u * u + 1.0;
	}

	private static inline function backIn(t:Float):Float
	{
		return t * t * (2.70158 * t - 1.70158);
	}

	private static inline function backOut(t:Float):Float
	{
		var u = t - 1.0;
		return u * u * (2.70158 * u + 1.70158) + 1.0;
	}

	private static function starlingElasticIn(t:Float):Float
	{
		if (t == 0.0 || t == 1.0) return t;
		var u = t - 1.0;
		return -Math.pow(2.0, 10.0 * u) * Math.sin((u - 0.075) * TWO_PI / 0.3);
	}

	private static function starlingElasticOut(t:Float):Float
	{
		if (t == 0.0 || t == 1.0) return t;
		return Math.pow(2.0, -10.0 * t) * Math.sin((t - 0.075) * TWO_PI / 0.3) + 1.0;
	}

	private static function bounceOut(t:Float):Float
	{
		if (t < 1.0 / 2.75) return 7.5625 * t * t;
		if (t < 2.0 / 2.75)
		{
			var u = t - 1.5 / 2.75;
			return 7.5625 * u * u + 0.75;
		}
		if (t < 2.5 / 2.75)
		{
			var u = t - 2.25 / 2.75;
			return 7.5625 * u * u + 0.9375;
		}
		var u = t - 2.625 / 2.75;
		return 7.5625 * u * u + 0.984375;
	}

	private static inline function smoothStep(t:Float):Float
	{
		return t * t * (t * -2.0 + 3.0);
	}

	private static inline function smootherStep(t:Float):Float
	{
		return t * t * t * (t * (t * 6.0 - 15.0) + 10.0);
	}
}
