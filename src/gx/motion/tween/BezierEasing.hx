package gx.motion.tween;

import gx.errors.ArgumentError;

/**
 * Factory for CSS-style cubic Bezier easing functions.
 *
 * Based on [gre/bezier-easing](https://github.com/gre/bezier-easing); see THIRD-PARTY-NOTICES.md.
 */
class BezierEasing
{
	private static inline var NEWTON_ITERATIONS:Int = 4;
	private static inline var NEWTON_MIN_SLOPE:Float = 0.001;
	private static inline var SUBDIVISION_PRECISION:Float = 0.0000001;
	private static inline var SUBDIVISION_MAX_ITERATIONS:Int = 10;
	private static inline var SPLINE_TABLE_SIZE:Int = 11;
	private static var SAMPLE_STEP_SIZE:Float = 1.0 / (SPLINE_TABLE_SIZE - 1.0);

	/**
	 * Creates a cubic Bezier easing function.
	 *
	 * @param x1 First control point x coordinate in the range `0..1`.
	 * @param y1 First control point y coordinate.
	 * @param x2 Second control point x coordinate in the range `0..1`.
	 * @param y2 Second control point y coordinate.
	 * @return An easing function mapping `0..1` to `0..1`.
	 * @throws ArgumentError When either x control point lies outside `0..1`.
	 */
	public static function create(x1:Float, y1:Float, x2:Float, y2:Float):Float->Float
	{
		if (x1 < 0.0 || x1 > 1.0 || x2 < 0.0 || x2 > 1.0)
		{
			throw new ArgumentError("BezierEasing x values must be in range [0, 1].");
		}

		if (x1 == y1 && x2 == y2)
		{
			return linearEasing;
		}

		var sampleValues:Array<Float> = [];
		for (index in 0...SPLINE_TABLE_SIZE)
		{
			sampleValues[index] = calcBezier(index * SAMPLE_STEP_SIZE, x1, x2);
		}

		function getTForX(x:Float):Float
		{
			var intervalStart = 0.0;
			var currentSample = 1;
			var lastSample = SPLINE_TABLE_SIZE - 1;

			while (currentSample != lastSample && sampleValues[currentSample] <= x)
			{
				intervalStart += SAMPLE_STEP_SIZE;
				currentSample++;
			}

			currentSample--;
			var distance = (x - sampleValues[currentSample]) / (sampleValues[currentSample + 1] - sampleValues[currentSample]);
			var guessForT = intervalStart + distance * SAMPLE_STEP_SIZE;
			var initialSlope = getSlope(guessForT, x1, x2);
			if (initialSlope >= NEWTON_MIN_SLOPE)
			{
				var t = newtonRaphsonIterate(x, guessForT, x1, x2);
				// Where the curve is steep the steps may not settle, or leave the interval
				if (Math.abs(calcBezier(t, x1, x2) - x) <= SUBDIVISION_PRECISION) return t;
				return binarySubdivide(x, intervalStart, intervalStart + SAMPLE_STEP_SIZE, x1, x2);
			}
			if (initialSlope == 0.0) return guessForT;
			return binarySubdivide(x, intervalStart, intervalStart + SAMPLE_STEP_SIZE, x1, x2);
		}

		return function(ratio:Float):Float
		{
			if (ratio == 0.0) return 0.0;
			if (ratio == 1.0) return 1.0;
			return calcBezier(getTForX(ratio), y1, y2);
		};
	}

	private static function calcBezier(t:Float, a1:Float, a2:Float):Float
	{
		return (((1.0 - 3.0 * a2 + 3.0 * a1) * t + (3.0 * a2 - 6.0 * a1)) * t + (3.0 * a1)) * t;
	}

	private static function getSlope(t:Float, a1:Float, a2:Float):Float
	{
		return 3.0 * (1.0 - 3.0 * a2 + 3.0 * a1) * t * t + 2.0 * (3.0 * a2 - 6.0 * a1) * t + (3.0 * a1);
	}

	private static function binarySubdivide(ratio:Float, a:Float, b:Float, x1:Float, x2:Float):Float
	{
		var currentX = 0.0;
		var t = 0.0;
		var iteration = 0;
		do
		{
			t = a + (b - a) / 2.0;
			currentX = calcBezier(t, x1, x2) - ratio;
			if (currentX > 0.0) b = t;
			else a = t;
			iteration++;
		}
		while (Math.abs(currentX) > SUBDIVISION_PRECISION && iteration < SUBDIVISION_MAX_ITERATIONS);

		return t;
	}

	private static function newtonRaphsonIterate(x:Float, t:Float, x1:Float, x2:Float):Float
	{
		for (_ in 0...NEWTON_ITERATIONS)
		{
			var currentSlope = getSlope(t, x1, x2);
			if (currentSlope == 0.0) return t;
			var currentX = calcBezier(t, x1, x2) - x;
			t -= currentX / currentSlope;
		}
		return t;
	}

	private static function linearEasing(ratio:Float):Float
	{
		return ratio;
	}
}
