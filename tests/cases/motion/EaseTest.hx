package cases.motion;

import gx.motion.Juggler;
import gx.motion.tween.Ease;
import gx.motion.tween.Transitions;
import gx.motion.tween.Tween;
import utest.Assert;
import utest.Test;

/**
 * Every built-in transition name evaluated as an `Ease` gives the formula it replaced: Starling's from the earlier
 * `Transitions` functions, Flixel's from `FlxEase`.
 */
class EaseTest extends Test
{
	static final SAMPLES:Array<Float> = [0.0, 0.05, 0.1, 0.2, 0.25, 0.3, 0.33, 0.4, 0.45, 0.5, 0.55, 0.6, 0.7, 0.75, 0.8, 0.9, 0.95, 1.0];

	public function testStarlingNamesMatchTheirFormulas():Void
	{
		for (name => reference in Reference.starling())
		{
			var ease = Transitions.getEase(name);
			Assert.notEquals(Ease.CUSTOM, ease, name);
			for (t in SAMPLES) Assert.floatEquals(reference(t), Ease.apply(ease, t), 1e-9, name + " at " + t);
		}
	}

	public function testFlixelNamesMatchTheirFormulas():Void
	{
		for (name => reference in Reference.flixel())
		{
			var ease = Transitions.getEase(name);
			Assert.notEquals(Ease.CUSTOM, ease, name);
			for (t in SAMPLES) Assert.floatEquals(reference(t), Ease.apply(ease, t), 1e-9, name + " at " + t);
		}
	}

	public function testFlixelSpellingsAreTheSameCurves():Void
	{
		Assert.equals(Transitions.getEase("backIn"), Ease.BACK_IN);
		Assert.equals(Transitions.getEase("cubeInOut"), Ease.CUBE_IN_OUT);
		Assert.equals(Transitions.getEase("bounceOut"), Ease.BOUNCE_OUT);
		Assert.equals(Ease.EASE_OUT_BACK, Ease.BACK_OUT);
	}

	public function testHoldKeepsTheStartUntilTheEnd():Void
	{
		Assert.equals(Ease.HOLD, Transitions.getEase("hold"));
		Assert.equals(0.0, Ease.apply(Ease.HOLD, 0.0));
		Assert.equals(0.0, Ease.apply(Ease.HOLD, 0.999));
		Assert.equals(1.0, Ease.apply(Ease.HOLD, 1.0));
	}

	public function testGetTransitionStillGivesAFunction():Void
	{
		var func = Transitions.getTransition("sineInOut");
		Assert.notNull(func);
		Assert.floatEquals(Ease.apply(Ease.SINE_IN_OUT, 0.3), func(0.3));
		Assert.isNull(Transitions.getTransition("noSuchEase"));
		Assert.equals(Ease.CUSTOM, Transitions.getEase("noSuchEase"));
	}

	public function testRegisteredFunctionReplacesABuiltInName():Void
	{
		Transitions.register("testHalf", t -> t * 0.5);
		Assert.equals(Ease.CUSTOM, Transitions.getEase("testHalf"));

		var target = new TestTarget();
		var tween = new Tween(target, 1.0).curve(Transitions.getTransition("testHalf"));
		tween.animate(TestTarget.VALUE, 10.0);
		tween.advanceTime(0.5);
		Assert.floatEquals(2.5, target.value);

		Transitions.registerEase("testHalf", Ease.LINEAR);
		Assert.equals(Ease.LINEAR, Transitions.getEase("testHalf"));
	}

	public function testTweenEasesByEaseOrFunctionAlike():Void
	{
		var byEase = new TestTarget();
		var byFunction = new TestTarget();
		var tweens = [
			new Tween(byEase, 1.0, Ease.QUAD_OUT).animate(TestTarget.VALUE, 100.0),
			new Tween(byFunction, 1.0).curve((t:Float) -> -t * (t - 2.0)).animate(TestTarget.VALUE, 100.0),
		];
		for (tween in tweens) tween.advanceTime(0.3);
		Assert.floatEquals(51.0, byEase.value);
		Assert.floatEquals(51.0, byFunction.value);
		Assert.floatEquals(0.51, tweens[0].progress);
	}

	public function testBuiltInCurvesLandExactlyOnTheirEnds():Void
	{
		// Flixel's expo stops 2^-10 short of 1 by its formula; a tween still lands on its end value
		var out = new TestTarget();
		var inward = new TestTarget(5.0);
		new Tween(out, 1.0, Ease.EXPO_OUT).animate(TestTarget.VALUE, 100.0).advanceTime(1.0);
		Assert.equals(100.0, out.value);
		var tween = new Tween(inward, 1.0, Ease.EXPO_IN).animate(TestTarget.VALUE, 10.0);
		tween.advanceTime(0.0001);
		tween.advanceTime(0.9999);
		Assert.equals(10.0, inward.value);
	}

	public function testJugglerKeepsTasksInStepThroughRemovalAndCompaction():Void
	{
		var juggler = new Juggler();
		var short = new TestTarget();
		var removed = new TestTarget();
		var long = new TestTarget();
		juggler.tween(short, 0.5).animate(TestTarget.VALUE, 1.0);
		var removedHandle = juggler.tween(removed, 2.0).animate(TestTarget.VALUE, 1.0).handle;
		juggler.tween(long, 2.0).animate(TestTarget.VALUE, 1.0);

		juggler.advanceTime(0.5); // short finishes during the advance
		juggler.stop(removedHandle); // outside an advance
		juggler.advanceTime(0.5);
		juggler.advanceTime(1.0);

		Assert.floatEquals(1.0, short.value);
		Assert.floatEquals(0.25, removed.value);
		Assert.floatEquals(1.0, long.value);
		Assert.isTrue(juggler.isEmpty);
	}
}

/** The formulas the built-in names stood for before `Ease`. */
private class Reference
{
	public static function starling():Map<String, Float->Float>
	{
		return [
			"linear" => t -> t,
			"easeIn" => easeIn,
			"easeOut" => easeOut,
			"easeInOut" => t -> combined(easeIn, easeOut, t),
			"easeOutIn" => t -> combined(easeOut, easeIn, t),
			"easeInBack" => easeInBack,
			"easeOutBack" => easeOutBack,
			"easeInOutBack" => t -> combined(easeInBack, easeOutBack, t),
			"easeOutInBack" => t -> combined(easeOutBack, easeInBack, t),
			"easeInElastic" => easeInElastic,
			"easeOutElastic" => easeOutElastic,
			"easeInOutElastic" => t -> combined(easeInElastic, easeOutElastic, t),
			"easeOutInElastic" => t -> combined(easeOutElastic, easeInElastic, t),
			"easeInBounce" => easeInBounce,
			"easeOutBounce" => easeOutBounce,
			"easeInOutBounce" => t -> combined(easeInBounce, easeOutBounce, t),
			"easeOutInBounce" => t -> combined(easeOutBounce, easeInBounce, t),
		];
	}

	public static function flixel():Map<String, Float->Float>
	{
		var halfPi = Math.PI / 2;
		var period = 0.4;
		return [
			"quadIn" => t -> t * t,
			"quadOut" => t -> -t * (t - 2),
			"quadInOut" => t -> t <= .5 ? t * t * 2 : 1 - (t - 1) * (t - 1) * 2,
			"cubeIn" => t -> t * t * t,
			"cubeOut" => t -> 1 + (t - 1) * (t - 1) * (t - 1),
			"cubeInOut" => t -> t <= .5 ? t * t * t * 4 : 1 + (t - 1) * (t - 1) * (t - 1) * 4,
			"quartIn" => t -> t * t * t * t,
			"quartOut" => t -> -((t - 1) * (t - 1) * (t - 1) * (t - 1) - 1),
			"quartInOut" => t -> t <= .5 ? t * t * t * t * 8 : (1 - Math.pow(t * 2 - 2, 4)) / 2 + .5,
			"quintIn" => t -> t * t * t * t * t,
			"quintOut" => t -> Math.pow(t - 1, 5) + 1,
			"quintInOut" => t -> t * 2 < 1 ? Math.pow(t * 2, 5) / 2 : (Math.pow(t * 2 - 2, 5) + 2) / 2,
			"smoothStepIn" => t -> 2 * smoothStep(t / 2),
			"smoothStepOut" => t -> 2 * smoothStep(t / 2 + 0.5) - 1,
			"smoothStepInOut" => smoothStep,
			"smootherStepIn" => t -> 2 * smootherStep(t / 2),
			"smootherStepOut" => t -> 2 * smootherStep(t / 2 + 0.5) - 1,
			"smootherStepInOut" => smootherStep,
			"sineIn" => t -> -Math.cos(halfPi * t) + 1,
			"sineOut" => t -> Math.sin(halfPi * t),
			"sineInOut" => t -> -Math.cos(Math.PI * t) / 2 + .5,
			"bounceIn" => t -> 1 - easeOutBounce(1 - t),
			"bounceOut" => easeOutBounce,
			"bounceInOut" => t -> t < 0.5 ? (1 - easeOutBounce(1 - 2 * t)) / 2 : (1 + easeOutBounce(2 * t - 1)) / 2,
			"circIn" => t -> -(Math.sqrt(1 - t * t) - 1),
			"circOut" => t -> Math.sqrt(1 - (t - 1) * (t - 1)),
			"circInOut" => t -> t <= .5 ? (Math.sqrt(1 - t * t * 4) - 1) / -2 : (Math.sqrt(1 - (t * 2 - 2) * (t * 2 - 2)) + 1) / 2,
			"expoIn" => t -> Math.pow(2, 10 * (t - 1)),
			"expoOut" => t -> -Math.pow(2, -10 * t) + 1,
			"expoInOut" => t -> t < .5 ? Math.pow(2, 10 * (t * 2 - 1)) / 2 : (-Math.pow(2, -10 * (t * 2 - 1)) + 2) / 2,
			"backIn" => t -> t * t * (2.70158 * t - 1.70158),
			"backOut" => t -> 1 - (t - 1) * (t - 1) * (-2.70158 * (t - 1) - 1.70158),
			"backInOut" => backInOut,
			"elasticIn" => t -> -(Math.pow(2, 10 * (t - 1)) * Math.sin((t - 1 - (period / (2 * Math.PI) * Math.asin(1))) * (2 * Math.PI) / period)),
			"elasticOut" => t -> Math.pow(2, -10 * t) * Math.sin((t - (period / (2 * Math.PI) * Math.asin(1))) * (2 * Math.PI) / period) + 1,
			"elasticInOut" => t -> t < 0.5 ? -0.5 * (Math.pow(2, 10 * (t - 0.5)) * Math.sin((t - 0.5 - period / 4) * (2 * Math.PI) / period)) : Math.pow(2,
				-10 * (t - 0.5)) * Math.sin((t - 0.5 - period / 4) * (2 * Math.PI) / period) * 0.5 + 1,
		];
	}

	static function combined(start:Float->Float, end:Float->Float, t:Float):Float
	{
		return t < 0.5 ? 0.5 * start(t * 2.0) : 0.5 * end((t - 0.5) * 2.0) + 0.5;
	}

	static function easeIn(t:Float):Float
	{
		return t * t * t;
	}

	static function easeOut(t:Float):Float
	{
		var u = t - 1.0;
		return u * u * u + 1.0;
	}

	static function easeInBack(t:Float):Float
	{
		var s = 1.70158;
		return t * t * ((s + 1.0) * t - s);
	}

	static function easeOutBack(t:Float):Float
	{
		var u = t - 1.0;
		var s = 1.70158;
		return u * u * ((s + 1.0) * u + s) + 1.0;
	}

	static function easeInElastic(t:Float):Float
	{
		if (t == 0.0 || t == 1.0) return t;
		var p = 0.3;
		var s = p / 4.0;
		var u = t - 1.0;
		return -Math.pow(2.0, 10.0 * u) * Math.sin((u - s) * (2.0 * Math.PI) / p);
	}

	static function easeOutElastic(t:Float):Float
	{
		if (t == 0.0 || t == 1.0) return t;
		var p = 0.3;
		var s = p / 4.0;
		return Math.pow(2.0, -10.0 * t) * Math.sin((t - s) * (2.0 * Math.PI) / p) + 1.0;
	}

	static function easeInBounce(t:Float):Float
	{
		return 1.0 - easeOutBounce(1.0 - t);
	}

	static function easeOutBounce(t:Float):Float
	{
		var s = 7.5625;
		var p = 2.75;
		if (t < 1.0 / p) return s * t * t;
		if (t < 2.0 / p)
		{
			t -= 1.5 / p;
			return s * t * t + 0.75;
		}
		if (t < 2.5 / p)
		{
			t -= 2.25 / p;
			return s * t * t + 0.9375;
		}
		t -= 2.625 / p;
		return s * t * t + 0.984375;
	}

	static function smoothStep(t:Float):Float
	{
		return t * t * (t * -2 + 3);
	}

	static function smootherStep(t:Float):Float
	{
		return t * t * t * (t * (t * 6 - 15) + 10);
	}

	static function backInOut(t:Float):Float
	{
		t *= 2;
		if (t < 1) return t * t * (2.70158 * t - 1.70158) / 2;
		t -= 2;
		return (1 - t * t * (-2.70158 * t - 1.70158)) / 2 + .5;
	}
}
