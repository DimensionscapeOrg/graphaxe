package cases.motion;

import gx.motion.DelayedCall;
import gx.motion.Juggler;
import utest.Assert;
import utest.Test;

/** A delayed call by itself and in a juggler: when it calls, how often, and what `complete` does. */
class DelayedCallTest extends Test
{
	public function testCallsOnceTheDelayHasPassed():Void
	{
		var calls = 0;
		var call = new DelayedCall(() -> calls++, 1.0);
		call.advanceTime(0.75);
		Assert.equals(0, calls);
		Assert.floatEquals(0.75, call.currentTime);
		Assert.isFalse(call.isComplete);
		call.advanceTime(0.25);
		Assert.equals(1, calls);
		Assert.isTrue(call.isComplete);
		call.advanceTime(5.0);
		Assert.equals(1, calls);
	}

	public function testRepeatsAndCountsDown():Void
	{
		var calls = 0;
		var call = new DelayedCall(() -> calls++, 0.5, 3);
		call.advanceTime(0.5);
		Assert.equals(1, calls);
		Assert.equals(2, call.repeatCount);
		Assert.floatEquals(0.0, call.currentTime); // the next cycle starts at once, and no time passes twice
		call.advanceTime(0.75);
		Assert.equals(2, calls);
		Assert.floatEquals(0.25, call.currentTime);
		Assert.isFalse(call.isComplete);
		call.advanceTime(0.25);
		Assert.equals(3, calls);
		Assert.isTrue(call.isComplete);
	}

	public function testANegativeRepeatCountRepeatsForEver():Void
	{
		var calls = 0;
		var call = new DelayedCall(() -> calls++, 0.5, -1);
		Assert.equals(0, call.repeatCount);
		for (_ in 0...10) call.advanceTime(0.5);
		Assert.equals(10, calls);
		Assert.equals(0, call.repeatCount);
		Assert.isFalse(call.isComplete);
	}

	public function testCompleteMakesTheCallNowAndOnlyOnce():Void
	{
		var juggler = new Juggler();
		var calls = 0;
		var call = juggler.delayCall(() -> calls++, 1.0);
		var handle = call.handle;
		juggler.advanceTime(0.25);
		call.complete();
		Assert.equals(1, calls);
		Assert.isFalse(juggler.isActive(handle));
		Assert.isTrue(juggler.isEmpty);
		juggler.advanceTime(1.0);
		Assert.equals(1, calls);
	}

	public function testCompleteOnARepeatingCallEndsOneCycle():Void
	{
		var juggler = new Juggler();
		var calls = 0;
		var call = juggler.repeatCall(() -> calls++, 1.0, 2);
		juggler.advanceTime(0.75);
		call.complete();
		Assert.equals(1, calls);
		Assert.isTrue(juggler.contains(call));
		juggler.advanceTime(0.75); // a whole cycle from now, not what was left of the last one
		Assert.equals(1, calls);
		juggler.advanceTime(0.25);
		Assert.equals(2, calls);
		Assert.isTrue(juggler.isEmpty);
	}

	public function testCompleteOutsideAJuggler():Void
	{
		var calls = 0;
		var call = new DelayedCall(() -> calls++, 1.0);
		call.complete();
		call.complete();
		Assert.equals(1, calls);
	}

	public function testACallThatStopsItselfAndStartsAnotherFromComplete():Void
	{
		// Stopped outside an advance it is free at once, so the call it starts may be the same object
		var juggler = new Juggler();
		var log:Array<String> = [];
		var call:DelayedCall = null;
		call = juggler.repeatCall(function()
		{
			log.push("first");
			juggler.remove(call);
			juggler.repeatCall(() -> log.push("second"), 1.0, 3);
		}, 1.0, 3);
		call.complete();
		for (_ in 0...5) juggler.advanceTime(1.0);
		Assert.same(["first", "second", "second", "second"], log);
		Assert.isTrue(juggler.isEmpty);
	}

	public function testACallThatThrowsIsMadeOnce():Void
	{
		for (count in [1, 3, 0])
		{
			var juggler = new Juggler(), calls = 0, after = 0;
			juggler.repeatCall(function()
			{
				calls++;
				if (calls == 1) throw "call";
			}, 1.0, count);
			juggler.repeatCall(() -> after++, 0.25, 0);

			Assert.raises(() -> juggler.advanceTime(1.0), String);
			after = 0;
			for (_ in 0...3) juggler.advanceTime(0.25);
			Assert.equals(1, calls, 'repeats $count');
			Assert.equals(3, after);
			for (_ in 0...8) juggler.advanceTime(0.25);
			Assert.equals(count == 1 ? 1 : 3, calls, 'repeats $count');
			juggler.advanceTime(1.25);
			Assert.equals(count == 0 ? 5 : count, calls, 'repeats $count');
		}
	}

	public function testAPooledCallIsReusedAndOneMadeWithNewIsNot():Void
	{
		var juggler = new Juggler();
		var pooled = juggler.delayCall(() -> {}, 0.5);
		juggler.advanceTime(0.5);
		Assert.isNull(pooled.callback); // let go of, with whatever it held
		Assert.isTrue(juggler.delayCall(() -> {}, 0.5) == pooled);

		var callback = () -> {};
		var mine = new DelayedCall(callback, 0.5);
		juggler.add(mine);
		juggler.advanceTime(0.5);
		Assert.isTrue(mine.isComplete);
		Assert.isTrue(mine.callback == callback);
	}
}
