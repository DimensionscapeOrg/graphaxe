package cases.motion;

import gx.motion.DelayedCall;
import gx.motion.Juggler;
import utest.Assert;
import utest.Test;

/**
 * Regression coverage for the DelayedCall use-after-cancel fix
 * (gx.motion.DelayedCall.step + gx.motion.Juggler managed removal).
 *
 * A repeating call whose callback removes it from the juggler used to keep
 * firing for the rest of the intervals in the same advanceTime, because the
 * step() drain loop had no cancellation check. The fix sets a `cancelled` flag
 * on managed removal and breaks the drain loop once it is set.
 */
class DelayedCallCancelTest extends Test
{
	public function testSelfCancelStopsRepeatDrain():Void
	{
		var juggler = new Juggler();
		var fires = 0;
		var call:DelayedCall = null;
		call = juggler.repeatCall(function():Void
		{
			fires++;
			juggler.remove(call); // cancel from inside the callback
		}, 1.0, 0); // interval 1.0s, infinite repeat

		juggler.advanceTime(10.0); // spans ~10 intervals in a single tick

		Assert.equals(1, fires); // old code re-fired for every remaining interval
		Assert.isFalse(juggler.contains(call));
	}

	// A normal finite repeat still fires exactly repeatCount times across a
	// multi-interval advance (locks in the non-cancel drain behavior).
	public function testFiniteRepeatFiresExpectedCount():Void
	{
		var juggler = new Juggler();
		var fires = 0;
		juggler.repeatCall(function():Void fires++, 1.0, 3); // 3 times

		juggler.advanceTime(10.0);

		Assert.equals(3, fires);
	}
}
