package cases.motion;

import gx.motion.tween.Tween;
import utest.Assert;
import utest.Test;

/**
 * Regression coverage for `gx.motion.tween.Tween.advanceTime` cycle draining.
 *
 * The carry-over handling was rewritten from tail recursion to an iterative
 * loop so a single large delta (a frame hitch on a repeating tween) drains all
 * crossed cycles without recursing once per cycle. The loop also re-checks
 * `paused` after each callback, so a callback that pauses the tween mid-advance
 * stops the drain (matching the old recursion's entry guard).
 */
class TweenAdvanceTimeTest extends Test
{
	// A single advance spanning several whole cycles fires lifecycle callbacks
	// the correct number of times (locks in the multi-cycle behavior).
	public function testMultiCycleAdvanceFiresCallbacksCorrectly():Void
	{
		var target = {value: 0.0};
		var starts = 0;
		var repeats = 0;
		var repeatStarts = 0;
		var completes = 0;

		var tween = new Tween(target, 1.0);
		tween.animate("value", 10.0);
		tween.repeat(3); // 3 cycles total -> 2 repeat boundaries
		tween.configure({
			onStart: function():Void starts++,
			onRepeat: function():Void repeats++,
			onRepeatStart: function():Void repeatStarts++,
			onComplete: function():Void completes++,
		});

		// Three full cycles (duration 1.0 each, no repeat delay) in ONE advance.
		tween.advanceTime(3.0);

		Assert.equals(1, starts);
		Assert.equals(2, repeats);
		Assert.equals(2, repeatStarts);
		Assert.equals(1, completes);
		Assert.isTrue(tween.finished);
		Assert.floatEquals(10.0, target.value);
	}

	// A huge delta spanning many cycles in one call must complete iteratively.
	// The old recursive implementation recursed once per crossed cycle and blew
	// the stack at this depth; the loop drains them without overflowing.
	public function testHugeMultiCycleAdvanceDoesNotOverflow():Void
	{
		var target = {value: 0.0};
		var completes = 0;

		var tween = new Tween(target, 0.001);
		tween.animate("value", 1.0);
		tween.repeat(200000); // 200k cycles bounded by repeatCount, not by time
		tween.configure({onComplete: function():Void completes++});

		// One delta far past the total duration: all cycles drain in this call.
		tween.advanceTime(1.0e9);

		Assert.isTrue(tween.finished);
		Assert.equals(1, completes);
	}

	// A callback that pauses the tween mid-advance must stop the carry-over
	// drain instead of running every remaining cycle in the same tick.
	public function testCallbackPauseStopsCarryOverDrain():Void
	{
		var target = {value: 0.0};
		var repeats = 0;

		var tween = new Tween(target, 1.0);
		tween.animate("value", 10.0);
		tween.repeat(5);
		tween.configure({
			onRepeat: function():Void
			{
				repeats++;
				tween.pause();
			},
		});

		// Five cycles' worth of time, but the first repeat boundary pauses us.
		tween.advanceTime(5.0);

		Assert.isTrue(tween.paused);
		Assert.isFalse(tween.finished);
		Assert.equals(1, repeats); // drain stopped after the first boundary
		Assert.isTrue(tween.currentCycle <= 1);
	}
}
