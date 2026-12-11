package cases.motion;

import gx.errors.ArgumentError;
import gx.errors.StateError;
import gx.motion.DelayedCall;
import gx.motion.IAdvanceable;
import gx.motion.Juggler;
import gx.motion.MotionHandle;
import gx.motion.tween.Tween;
import utest.Assert;
import utest.Test;

/** What a juggler does with what it runs: adding, removing, finding and counting it, also in the middle of an advance. */
class JugglerTasksTest extends Test
{
	public function testAddingAnObjectTwiceRunsItOnce():Void
	{
		var juggler = new Juggler();
		var first = new Recorder();
		var second = new Recorder();
		juggler.add(first);
		juggler.add(second);
		juggler.add(first); // the first in the list too, not only a later one
		Assert.equals(2, juggler.count);
		juggler.advanceTime(0.5);
		Assert.same([0.5], first.times);
		Assert.same([0.5], second.times);
	}

	public function testAddingATaskTwiceRunsItOnce():Void
	{
		var juggler = new Juggler();
		var target = new TestTarget();
		var tween = new Tween(target, 1.0).animate(TestTarget.VALUE, 1.0);
		juggler.add(tween);
		var handle = tween.handle;
		juggler.add(tween);
		Assert.equals(1, juggler.count);
		Assert.equals(handle, tween.handle);
		juggler.advanceTime(0.25);
		Assert.floatEquals(0.25, target.value);
	}

	public function testATaskRunsInOneJugglerAtATime():Void
	{
		var first = new Juggler();
		var second = new Juggler();
		var tween = new Tween(new TestTarget(), 1.0);
		first.add(tween);
		Assert.raises(() -> second.add(tween), StateError);
		Assert.isFalse(second.remove(tween)); // not this one's to remove
		Assert.isFalse(second.contains(tween));
		Assert.isTrue(first.contains(tween));
		Assert.isTrue(first.remove(tween));
		second.add(tween);
		Assert.isTrue(second.contains(tween));
	}

	public function testNullIsRefusedOrIgnored():Void
	{
		var juggler = new Juggler();
		Assert.raises(() -> juggler.add(null), ArgumentError);
		Assert.raises(() -> juggler.delayCall(null, 1.0), ArgumentError);
		Assert.raises(() -> juggler.repeatCall(null, 1.0), ArgumentError);
		Assert.isFalse(juggler.remove(null));
		Assert.isFalse(juggler.contains(null));
		// A tween may have no target, but asking for the tweens of nothing finds none and stops none
		juggler.tween(null, 1.0);
		juggler.delayCall(() -> {}, 1.0);
		Assert.isFalse(juggler.containsTweens(null));
		juggler.removeTweens(null);
		Assert.equals(2, juggler.count);
	}

	public function testRemoveSaysWhetherItRanTheObject():Void
	{
		var juggler = new Juggler();
		var object = new Recorder();
		Assert.isFalse(juggler.remove(object));
		Assert.equals(0, juggler.count);
		juggler.add(object);
		Assert.isTrue(juggler.contains(object));
		Assert.isTrue(juggler.remove(object));
		Assert.isFalse(juggler.contains(object));
		Assert.isFalse(juggler.remove(object));
		Assert.isTrue(juggler.isEmpty);
		juggler.advanceTime(1.0);
		Assert.same([], object.times);
	}

	public function testElapsedTimeIsBeforeTheTimeScale():Void
	{
		var juggler = new Juggler();
		var object = new Recorder();
		juggler.add(object);
		juggler.timeScale = 0.5;
		juggler.advanceTime(1.0);
		juggler.advanceTime(2.0);
		Assert.floatEquals(3.0, juggler.elapsedTime);
		Assert.same([0.5, 1.0], object.times);
		juggler.timeScale = 0.0; // paused: time passes, nothing runs
		juggler.advanceTime(1.0);
		Assert.floatEquals(4.0, juggler.elapsedTime);
		Assert.equals(2, object.times.length);
	}

	public function testPurgeStopsTasksAndOtherObjectsAlike():Void
	{
		var juggler = new Juggler();
		var object = new Recorder();
		var target = new TestTarget();
		juggler.add(object);
		var handle = juggler.tween(target, 1.0).animate(TestTarget.VALUE, 1.0).handle;
		juggler.purge();
		Assert.equals(0, juggler.count);
		Assert.isFalse(juggler.isActive(handle));
		juggler.advanceTime(1.0);
		Assert.same([], object.times);
		Assert.floatEquals(0.0, target.value);
		juggler.add(object); // and it can run again
		juggler.advanceTime(1.0);
		Assert.same([1.0], object.times);
	}

	public function testAHandleNamesNothingInAJugglerWithFewerSlots():Void
	{
		var busy = new Juggler();
		var handle = MotionHandle.NONE;
		for (_ in 0...3) handle = busy.delayCall(() -> {}, 1.0).handle;
		Assert.notNull(busy.find(handle));
		Assert.isNull(new Juggler().find(handle));
		Assert.isNull(busy.find(MotionHandle.NONE));
		Assert.equals(MotionHandle.NONE, new DelayedCall(() -> {}, 1.0).handle); // run by nobody
	}

	public function testAddedDuringAnAdvanceFirstRunsOnTheNext():Void
	{
		var juggler = new Juggler();
		var later = new Recorder();
		juggler.add(new Recorder(_ -> juggler.add(later)));
		juggler.advanceTime(0.25);
		Assert.same([], later.times);
		juggler.advanceTime(0.5);
		Assert.same([0.5], later.times);
	}

	public function testRemovedDuringAnAdvanceRunsNoMore():Void
	{
		var juggler = new Juggler();
		var target = new TestTarget();
		var object = new Recorder();
		var last = new Recorder();
		var handle = MotionHandle.NONE;
		juggler.add(new Recorder(function(_)
		{
			juggler.remove(object);
			juggler.stop(handle);
		}));
		juggler.add(object);
		handle = juggler.tween(target, 1.0).animate(TestTarget.VALUE, 1.0).handle;
		juggler.add(last);
		juggler.advanceTime(0.5);
		juggler.advanceTime(0.5);
		Assert.same([], object.times);
		Assert.floatEquals(0.0, target.value);
		Assert.same([0.5, 0.5], last.times); // what follows a removed one is neither skipped nor run twice
		Assert.equals(2, juggler.count);
	}

	public function testPurgeFromInsideAnAdvance():Void
	{
		var juggler = new Juggler();
		var after = new Recorder();
		var target = new TestTarget();
		juggler.delayCall(() -> juggler.purge(), 0.5);
		juggler.tween(target, 1.0).animate(TestTarget.VALUE, 1.0);
		juggler.add(after);
		juggler.advanceTime(0.5);
		Assert.isTrue(juggler.isEmpty);
		Assert.floatEquals(0.0, target.value);
		Assert.same([], after.times);
		juggler.add(after);
		juggler.advanceTime(1.0);
		Assert.same([1.0], after.times);
	}

	public function testATaskIsNotReusedUntilTheAdvanceThatStoppedItEnds():Void
	{
		var juggler = new Juggler();
		var target = new TestTarget();
		var stopped:Tween = juggler.tween(target, 1.0).animate(TestTarget.VALUE, 1.0);
		var fresh:Tween = null;
		juggler.add(new Recorder(function(_)
		{
			if (fresh != null) return;
			juggler.stop(stopped.handle);
			fresh = juggler.tween(new TestTarget(), 1.0);
		}));
		juggler.advanceTime(0.25);
		Assert.isFalse(fresh == stopped);
		Assert.isTrue(juggler.tween(new TestTarget(), 1.0) == stopped); // and then it is
	}

	public function testAnErrorLeavesTheJugglerWorking():Void
	{
		var juggler = new Juggler();
		var fails = true;
		var after = new Recorder();
		var tween = juggler.tween(new TestTarget(), 1.0);
		juggler.add(new Recorder(function(_)
		{
			if (!fails) return;
			fails = false;
			juggler.stop(tween.handle);
			throw "mine";
		}));
		juggler.add(after);
		Assert.raises(() -> juggler.advanceTime(0.5), String);
		Assert.equals(2, juggler.count);
		juggler.advanceTime(0.5);
		Assert.same([0.5], after.times);
		// The advance is over, so what it stopped is in the pool again
		Assert.isTrue(juggler.tween(new TestTarget(), 1.0) == tween);
	}

	public function testAJugglerAdvancedFromItsOwnTask():Void
	{
		var juggler = new Juggler();
		var other = new Recorder();
		var nested = false;
		juggler.add(new Recorder(function(_)
		{
			if (nested) return;
			nested = true;
			juggler.remove(other);
			juggler.advanceTime(0.125);
		}));
		juggler.add(other);
		var last = new Recorder();
		juggler.add(last);
		juggler.advanceTime(0.5);
		Assert.same([], other.times);
		Assert.same([0.125, 0.5], last.times); // the inner advance moved nothing the outer one still had to reach
	}

	public function testStartingAgainFromOnCompleteWhenStoppedByHand():Void
	{
		// Stopped outside an advance, a pooled tween is free at once: the one its onComplete starts may be the same object
		var juggler = new Juggler();
		var target = new TestTarget();
		var tween = juggler.tween(target, 1.0).animate(TestTarget.VALUE, 1.0);
		tween.onComplete(function()
		{
			juggler.removeTweens(target);
			juggler.tween(target, 1.0).animate(TestTarget.VALUE, 5.0);
		});
		tween.stop(true);
		Assert.floatEquals(1.0, target.value);
		Assert.equals(1, juggler.count);
		juggler.advanceTime(1.0);
		Assert.floatEquals(5.0, target.value);
	}
}

private class Recorder implements IAdvanceable
{
	public var times:Array<Float> = [];

	private var action:Float->Void;

	public function new(?action:Float->Void)
	{
		this.action = action;
	}

	public function advanceTime(time:Float):Void
	{
		times.push(time);
		if (action != null) action(time);
	}
}
