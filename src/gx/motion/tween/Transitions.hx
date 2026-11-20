package gx.motion.tween;

/**
 * Named easing transitions for {@link Tween}: one registry for every name.
 *
 * Built-in names resolve to an {@link Ease}, which a tween evaluates without calling a function value. Starling's
 * names (`easeOut`, `easeInOutBack`) and Flixel's (`quadOut`, `expoInOut`, `cubeIn`, `backOut`, `elasticOut`) are
 * both built in. {@link register} adds a name, or replaces one, with a function of your own.
 */
class Transitions
{
	/** Linear easing. */
	public static inline var LINEAR:String = "linear";
	/** No easing: the start value until the end (a timeline key held until the next, a cut). */
	public static inline var HOLD:String = "hold";
	/** Cubic ease-in. */
	public static inline var EASE_IN:String = "easeIn";
	/** Cubic ease-out. */
	public static inline var EASE_OUT:String = "easeOut";
	/** Cubic ease-in-out. */
	public static inline var EASE_IN_OUT:String = "easeInOut";
	/** Cubic ease-out-in. */
	public static inline var EASE_OUT_IN:String = "easeOutIn";
	/** Back ease-in. */
	public static inline var EASE_IN_BACK:String = "easeInBack";
	/** Back ease-out. */
	public static inline var EASE_OUT_BACK:String = "easeOutBack";
	/** Back ease-in-out. */
	public static inline var EASE_IN_OUT_BACK:String = "easeInOutBack";
	/** Back ease-out-in. */
	public static inline var EASE_OUT_IN_BACK:String = "easeOutInBack";
	/** Elastic ease-in. */
	public static inline var EASE_IN_ELASTIC:String = "easeInElastic";
	/** Elastic ease-out. */
	public static inline var EASE_OUT_ELASTIC:String = "easeOutElastic";
	/** Elastic ease-in-out. */
	public static inline var EASE_IN_OUT_ELASTIC:String = "easeInOutElastic";
	/** Elastic ease-out-in. */
	public static inline var EASE_OUT_IN_ELASTIC:String = "easeOutInElastic";
	/** Bounce ease-in. */
	public static inline var EASE_IN_BOUNCE:String = "easeInBounce";
	/** Bounce ease-out. */
	public static inline var EASE_OUT_BOUNCE:String = "easeOutBounce";
	/** Bounce ease-in-out. */
	public static inline var EASE_IN_OUT_BOUNCE:String = "easeInOutBounce";
	/** Bounce ease-out-in. */
	public static inline var EASE_OUT_IN_BOUNCE:String = "easeOutInBounce";

	private static var names:Map<String, Ease>;
	private static var custom:Map<String, Float->Float>;

	/**
	 * Returns a registered transition function.
	 *
	 * @param name Transition name.
	 * @return The easing function, or `null` when missing.
	 */
	public static function getTransition(name:String):Float->Float
	{
		if (names == null) registerDefaults();
		var func = custom.get(name);
		if (func != null) return func;
		var ease = names.get(name);
		return ease != null ? Ease.toFunction(ease) : null;
	}

	/**
	 * Returns the built-in curve a name stands for.
	 *
	 * @param name Transition name.
	 * @return The curve, or `Ease.CUSTOM` when the name is missing or was registered with a function.
	 */
	public static function getEase(name:String):Ease
	{
		if (names == null) registerDefaults();
		var ease = names.get(name);
		return ease != null ? ease : Ease.CUSTOM;
	}

	/**
	 * Registers or replaces a named transition function.
	 *
	 * @param name Transition name.
	 * @param func Easing function mapping `0..1` to `0..1`.
	 */
	public static function register(name:String, func:Float->Float):Void
	{
		if (names == null) registerDefaults();
		names.remove(name);
		custom.set(name, func);
	}

	/**
	 * Gives a built-in curve another name, replacing what the name stood for.
	 *
	 * @param name Transition name.
	 * @param ease The curve.
	 */
	public static function registerEase(name:String, ease:Ease):Void
	{
		if (names == null) registerDefaults();
		custom.remove(name);
		names.set(name, ease);
	}

	private static function registerDefaults():Void
	{
		names = new Map();
		custom = new Map();
		var defaults:Array<{name:String, ease:Ease}> = [
			{name: LINEAR, ease: Ease.LINEAR},
			{name: HOLD, ease: Ease.HOLD},
			{name: EASE_IN, ease: Ease.EASE_IN},
			{name: EASE_OUT, ease: Ease.EASE_OUT},
			{name: EASE_IN_OUT, ease: Ease.EASE_IN_OUT},
			{name: EASE_OUT_IN, ease: Ease.EASE_OUT_IN},
			{name: EASE_IN_BACK, ease: Ease.EASE_IN_BACK},
			{name: EASE_OUT_BACK, ease: Ease.EASE_OUT_BACK},
			{name: EASE_IN_OUT_BACK, ease: Ease.EASE_IN_OUT_BACK},
			{name: EASE_OUT_IN_BACK, ease: Ease.EASE_OUT_IN_BACK},
			{name: EASE_IN_ELASTIC, ease: Ease.EASE_IN_ELASTIC},
			{name: EASE_OUT_ELASTIC, ease: Ease.EASE_OUT_ELASTIC},
			{name: EASE_IN_OUT_ELASTIC, ease: Ease.EASE_IN_OUT_ELASTIC},
			{name: EASE_OUT_IN_ELASTIC, ease: Ease.EASE_OUT_IN_ELASTIC},
			{name: EASE_IN_BOUNCE, ease: Ease.EASE_IN_BOUNCE},
			{name: EASE_OUT_BOUNCE, ease: Ease.EASE_OUT_BOUNCE},
			{name: EASE_IN_OUT_BOUNCE, ease: Ease.EASE_IN_OUT_BOUNCE},
			{name: EASE_OUT_IN_BOUNCE, ease: Ease.EASE_OUT_IN_BOUNCE},
			// Flixel's names: cube, back and bounce are Starling's formulas.
			{name: "quadIn", ease: Ease.QUAD_IN},
			{name: "quadOut", ease: Ease.QUAD_OUT},
			{name: "quadInOut", ease: Ease.QUAD_IN_OUT},
			{name: "cubeIn", ease: Ease.EASE_IN},
			{name: "cubeOut", ease: Ease.EASE_OUT},
			{name: "cubeInOut", ease: Ease.EASE_IN_OUT},
			{name: "quartIn", ease: Ease.QUART_IN},
			{name: "quartOut", ease: Ease.QUART_OUT},
			{name: "quartInOut", ease: Ease.QUART_IN_OUT},
			{name: "quintIn", ease: Ease.QUINT_IN},
			{name: "quintOut", ease: Ease.QUINT_OUT},
			{name: "quintInOut", ease: Ease.QUINT_IN_OUT},
			{name: "smoothStepIn", ease: Ease.SMOOTH_STEP_IN},
			{name: "smoothStepOut", ease: Ease.SMOOTH_STEP_OUT},
			{name: "smoothStepInOut", ease: Ease.SMOOTH_STEP_IN_OUT},
			{name: "smootherStepIn", ease: Ease.SMOOTHER_STEP_IN},
			{name: "smootherStepOut", ease: Ease.SMOOTHER_STEP_OUT},
			{name: "smootherStepInOut", ease: Ease.SMOOTHER_STEP_IN_OUT},
			{name: "sineIn", ease: Ease.SINE_IN},
			{name: "sineOut", ease: Ease.SINE_OUT},
			{name: "sineInOut", ease: Ease.SINE_IN_OUT},
			{name: "circIn", ease: Ease.CIRC_IN},
			{name: "circOut", ease: Ease.CIRC_OUT},
			{name: "circInOut", ease: Ease.CIRC_IN_OUT},
			{name: "expoIn", ease: Ease.EXPO_IN},
			{name: "expoOut", ease: Ease.EXPO_OUT},
			{name: "expoInOut", ease: Ease.EXPO_IN_OUT},
			{name: "backIn", ease: Ease.EASE_IN_BACK},
			{name: "backOut", ease: Ease.EASE_OUT_BACK},
			{name: "backInOut", ease: Ease.EASE_IN_OUT_BACK},
			{name: "bounceIn", ease: Ease.EASE_IN_BOUNCE},
			{name: "bounceOut", ease: Ease.EASE_OUT_BOUNCE},
			{name: "bounceInOut", ease: Ease.EASE_IN_OUT_BOUNCE},
			{name: "elasticIn", ease: Ease.ELASTIC_IN},
			{name: "elasticOut", ease: Ease.ELASTIC_OUT},
			{name: "elasticInOut", ease: Ease.ELASTIC_IN_OUT},
		];
		for (entry in defaults) names.set(entry.name, entry.ease);
	}
}
