package cases.motion;

import gx.motion.Juggler;
import gx.motion.tween.BezierEasing;
import gx.motion.tween.Ease;
import gx.motion.tween.Tween;
import utest.Assert;
import utest.Test;

/** What a tween can be told: to wait, repeat, reflect, round, and what it tells whoever listens. */
class TweenOptionsTest extends Test
{
	public function testItWaitsForItsDelayThenStarts():Void
	{
		var target = new TestTarget(), starts = 0, updates = 0;
		var tween = new Tween(target, 2).animate(TestTarget.VALUE, 10).delay(1).onStart(() -> starts++).onUpdate(_ -> updates++);
		Assert.floatEquals(1, tween.delayTime);
		Assert.floatEquals(-1, tween.currentTime);
		Assert.equals(-1, tween.currentCycle);

		tween.advanceTime(1);
		Assert.equals(0, starts);
		Assert.equals(0, updates);
		Assert.floatEquals(0, target.value);

		tween.advanceTime(0.5);
		Assert.equals(1, starts);
		Assert.equals(1, updates);
		Assert.equals(0, tween.currentCycle);
		Assert.floatEquals(2.5, target.value);
		Assert.floatEquals(0.25, tween.progress);
		tween.advanceTime(0.5);
		Assert.equals(1, starts);
		Assert.floatEquals(5, target.value);

		// Told again, it waits for the last delay it was told, not for both
		Assert.floatEquals(-3, new Tween(target, 1).delay(1).delay(3).currentTime);
		Assert.floatEquals(0, new Tween(target, 1).delay(-1).currentTime);
	}

	public function testItRepeatsWithAWaitBetween():Void
	{
		var target = new TestTarget(), told:Array<String> = [];
		var tween = new Tween(target, 1).animate(TestTarget.VALUE, 10).repeat(3).repeatDelay(0.5);
		tween.onRepeat(() -> told.push("repeat")).onComplete(() -> told.push("complete"));
		Assert.equals(3, tween.repeatCount);

		tween.advanceTime(1);
		Assert.same(["repeat"], told);
		Assert.equals(2, tween.repeatCount);
		Assert.equals(1, tween.currentCycle);
		Assert.floatEquals(-0.5, tween.currentTime);
		tween.advanceTime(0.5);
		Assert.floatEquals(10, target.value); // still where the cycle ended
		tween.advanceTime(0.25);
		Assert.floatEquals(2.5, target.value);
		Assert.isFalse(tween.isComplete);

		tween.advanceTime(2.25);
		Assert.same(["repeat", "repeat", "complete"], told);
		Assert.isTrue(tween.finished);
		Assert.isTrue(tween.isComplete);
		Assert.floatEquals(10, target.value);
		tween.advanceTime(5);
		Assert.equals(3, told.length);
	}

	public function testZeroOrFewerCyclesRepeatForEver():Void
	{
		for (cycles in [0, -4])
		{
			var target = new TestTarget(), repeats = 0;
			var tween = new Tween(target, 1).animate(TestTarget.VALUE, 10).repeat(cycles).onRepeat(() -> repeats++);
			Assert.equals(0, tween.repeatCount);
			tween.advanceTime(100.5);
			Assert.equals(100, repeats);
			Assert.equals(0, tween.repeatCount);
			Assert.isFalse(tween.finished);
			Assert.floatEquals(5, target.value);
		}
	}

	public function testItComesBackEverySecondCycleWithAWaitOfItsOwn():Void
	{
		var target = new TestTarget();
		var tween = new Tween(target, 1, Ease.QUAD_IN).animate(TestTarget.VALUE, 10).repeat(0).reflect().repeatDelay(0.25).repeatReverseDelay(2);
		tween.advanceTime(1);
		Assert.floatEquals(-2, tween.currentTime); // before it comes back
		tween.advanceTime(2.25);
		Assert.floatEquals(10 * 0.75 * 0.75, target.value);
		tween.advanceTime(0.75);
		Assert.equals(0.0, target.value);
		Assert.floatEquals(-0.25, tween.currentTime); // before it goes again
		tween.advanceTime(0.75);
		Assert.floatEquals(10 * 0.5 * 0.5, target.value);

		// Without one of its own, it waits as long both ways
		tween = new Tween(target, 1).repeat(0).reflect().repeatDelay(0.25);
		tween.advanceTime(1);
		Assert.floatEquals(-0.25, tween.currentTime);
	}

	public function testSnappingWritesWholeNumbers():Void
	{
		var target = new TestTarget();
		var tween = new Tween(target, 1).animate(TestTarget.VALUE, 10).snapping();
		tween.advanceTime(0.33);
		Assert.equals(3.0, target.value);
		tween.advanceTime(0.03);
		Assert.equals(4.0, target.value);
		Assert.floatEquals(0.36, tween.progress);
	}

	public function testPausedItStaysWhereItIs():Void
	{
		var target = new TestTarget();
		var tween = new Tween(target, 1).animate(TestTarget.VALUE, 10);
		tween.advanceTime(0.5);
		Assert.isTrue(tween.pause().paused);
		tween.advanceTime(0.25);
		Assert.floatEquals(5, target.value);
		Assert.isFalse(tween.resume().paused);
		tween.advanceTime(0.25);
		Assert.floatEquals(7.5, target.value);
	}

	public function testOneToldTwiceOfAPropertyMovesItOnce():Void
	{
		var target = new TestTarget(4);
		var tween = new Tween(target, 1).animate(TestTarget.VALUE, 10).animate(TestTarget.VALUE, 20);
		Assert.floatEquals(20, tween.getEndValue(TestTarget.VALUE));
		Assert.isTrue(tween.animatesProperty(TestTarget.VALUE));
		Assert.isFalse(tween.animatesProperty(TestTarget.TINT));
		Assert.isTrue(Math.isNaN(tween.getEndValue(TestTarget.TINT)));
		tween.advanceTime(0.5);
		Assert.floatEquals(12, target.value);
	}

	public function testNoTimeAtAllIsDoneInTheNextStep():Void
	{
		for (duration in [0.0, -1.0])
		{
			var target = new TestTarget();
			var tween = new Tween(target, duration).animate(TestTarget.VALUE, 10);
			Assert.isTrue(tween.duration > 0);
			tween.advanceTime(0.016);
			Assert.isTrue(tween.finished);
			Assert.equals(10.0, target.value);
		}
	}

	public function testACurveOfItsOwnMayOvershootAndMeansNothingWhenNotANumber():Void
	{
		var target = new TestTarget();
		var tween = new Tween(target, 1).animate(TestTarget.VALUE, 10).curve(ratio -> ratio * 3);
		Assert.isTrue(tween.ease == Ease.CUSTOM);
		tween.advanceTime(0.5);
		Assert.floatEquals(15, target.value);
		tween.curve(_ -> Math.NaN).advanceTime(0.1);
		Assert.floatEquals(0, target.value);
		Assert.isTrue(tween.curve(null).ease == Ease.LINEAR);
		tween.advanceTime(0.1);
		Assert.floatEquals(7, target.value);
		Assert.isTrue(tween.curve(ratio -> 0).withEase(Ease.LINEAR).ease == Ease.LINEAR);
		tween.advanceTime(0.1);
		Assert.floatEquals(8, target.value);
	}

	public function testStoppingItCompleteWritesTheEndAndTellsOnce():Void
	{
		var target = new TestTarget(), told:Array<String> = [];
		var tween = new Tween(target, 1).animate(TestTarget.VALUE, 10).delay(5).pause();
		tween.onStart(() -> told.push("start")).onUpdate(tween -> told.push("update " + tween.progress));
		tween.onComplete(function()
		{
			told.push("complete");
			tween.stop(true);
		});
		tween.stop(true);
		Assert.same(["start", "update 1", "complete"], told);
		Assert.equals(10.0, target.value);
		Assert.isFalse(tween.paused);

		target.value = 3;
		var cut = new Tween(target, 1).animate(TestTarget.VALUE, 10).onComplete(() -> told.push("cut"));
		cut.advanceTime(0.5);
		cut.stop();
		cut.advanceTime(0.5);
		Assert.isTrue(cut.finished);
		Assert.floatEquals(6.5, target.value);
		Assert.equals(3, told.length);
	}

	public function testResetItIsAsNew():Void
	{
		var target = new TestTarget(), told = 0;
		var tween = new Tween(target, 1, Ease.QUAD_IN).animate(TestTarget.VALUE, 10).delay(2).repeat(5).repeatDelay(1).repeatReverseDelay(1).reflect().snapping();
		tween.onStart(() -> told++).onUpdate(_ -> told++).onRepeat(() -> told++).onComplete(() -> told++).chain(new Tween(null, 1)).pause();
		tween.reset(target, 2);
		Assert.isNull(tween.nextTween);
		Assert.isFalse(tween.paused);
		Assert.isFalse(tween.reversed);
		Assert.floatEquals(0, tween.delayTime);
		Assert.equals(1, tween.repeatCount);
		Assert.isFalse(tween.animatesProperty(TestTarget.VALUE));
		tween.animate(TestTarget.VALUE, 1);
		tween.advanceTime(1);
		Assert.floatEquals(0.5, target.value);
		tween.advanceTime(1);
		Assert.isTrue(tween.finished);
		Assert.equals(0, told);

		// One that ended can be used again too
		target.value = 0;
		tween.reset(target, 1).animate(TestTarget.VALUE, 1).advanceTime(0.5);
		Assert.isFalse(tween.finished);
		Assert.floatEquals(0.5, target.value);
	}

	public function testOnlyOneThatOverwritesStopsTheOthers():Void
	{
		var target = new TestTarget(), juggler = new Juggler();
		var first = new Tween(target, 1).animate(TestTarget.VALUE, 10), second = new Tween(target, 1).animate(TestTarget.TINT, 10);
		juggler.add(first);
		juggler.add(second);
		juggler.advanceTime(0.1);
		juggler.add(new Tween(target, 1).animate(TestTarget.VALUE, 0).overwrite(false));
		juggler.advanceTime(0.1);
		Assert.isTrue(juggler.contains(first));
		Assert.isTrue(juggler.contains(second));
		var last = new Tween(target, 1).animate(TestTarget.VALUE, 0).overwrite();
		juggler.add(last);
		Assert.isFalse(juggler.contains(first));
		Assert.isFalse(juggler.contains(second));
		Assert.isTrue(juggler.contains(last));
		juggler.advanceTime(1);
		Assert.floatEquals(0, target.value);
	}

	public function testABezierCurveIsTheCurve():Void
	{
		// Where the curve's x is known its y is too, so walk along it: a steep one, a flat one, CSS's own, and two that overshoot
		var curves:Array<Array<Float>> = [[0.25, 0.1, 0.25, 1], [0.42, 0, 0.58, 1], [0, 0, 1, 1], [1, 0, 0, 1], [0, 1, 1, 0], [0.9, 0.05, 1, 0.1], [0.3, -0.6, 0.7, 1.6], [0, 0.5, 0, 1]];
		for (points in curves)
		{
			var ease = BezierEasing.create(points[0], points[1], points[2], points[3]);
			Assert.equals(0.0, ease(0));
			Assert.equals(1.0, ease(1));
			for (step in 1...40)
			{
				var t = step / 40, x = along(t, points[0], points[2]), y = along(t, points[1], points[3]);
				Assert.floatEquals(y, ease(x), 0.002, 'cubic-bezier($points) at $x');
			}
		}
		var refused:Array<Array<Float>> = [[-0.1, 0, 1, 1], [1.1, 0, 1, 1], [0, 0, -0.1, 1], [0, 0, 1.1, 1]];
		for (points in refused)
		{
			Assert.raises(() -> BezierEasing.create(points[0], points[1], points[2], points[3]), gx.errors.ArgumentError);
		}
	}

	private static function along(t:Float, first:Float, second:Float):Float
	{
		return 3 * (1 - t) * (1 - t) * t * first + 3 * (1 - t) * t * t * second + t * t * t;
	}
}
