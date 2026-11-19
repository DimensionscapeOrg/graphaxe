package cases.motion;

import gx.display.Quad;
import gx.display.Sprite;
import gx.motion.Juggler;
import gx.motion.MotionHandle;
import gx.motion.scheduler.Scheduler;
import gx.motion.tween.Ease;
import gx.motion.tween.Tween;
import gx.motion.tween.TweenProperty;
import utest.Assert;
import utest.Test;

/** The juggler's handles, pooling, tags and order, and tweens on display objects and on a type's own properties. */
class JugglerTest extends Test
{
	public function testAStaleHandleStopsNothingOnceItsTweenIsReused():Void
	{
		var juggler = new Juggler();
		var first = new TestTarget();
		var handle = juggler.tween(first, 0.5).animate(TestTarget.VALUE, 1.0).handle;
		juggler.advanceTime(0.5); // done: the tween goes back to the pool

		Assert.isFalse(juggler.isActive(handle));
		var second = new TestTarget();
		var reused = juggler.tween(second, 1.0).animate(TestTarget.VALUE, 1.0);
		Assert.notEquals(handle, reused.handle);

		Assert.equals(MotionHandle.NONE, juggler.stop(handle)); // names the old tween: stops nothing
		juggler.advanceTime(1.0);
		Assert.floatEquals(1.0, second.value);
	}

	public function testFreeSlotsAreReusedOldestFirst():Void
	{
		// Three slots exist; one tween at a time then goes through all three in turn, not the same one again
		var juggler = new Juggler();
		for (_ in 0...3) juggler.tween(new TestTarget(), 0.1);
		juggler.advanceTime(0.1);
		var seen:Array<Int> = [];
		for (_ in 0...6)
		{
			seen.push(juggler.tween(new TestTarget(), 0.1).handle.slot);
			juggler.advanceTime(0.1);
		}
		Assert.same([0, 1, 2, 0, 1, 2], seen);
	}

	public function testStopByHandle():Void
	{
		var juggler = new Juggler();
		var a = new TestTarget();
		var handle = juggler.tween(a, 1.0).animate(TestTarget.VALUE, 1.0).handle;
		juggler.advanceTime(0.25);
		juggler.stop(handle);
		juggler.advanceTime(1.0);
		Assert.floatEquals(0.25, a.value);
		Assert.isTrue(juggler.isEmpty);
	}

	public function testAPartsOwnJugglerStopsAndPausesItsTasksTogether():Void
	{
		var screen = new Juggler();
		var part = screen.child();
		Assert.isTrue(screen.contains(part));
		var mine = new TestTarget();
		var theirs = new TestTarget();
		var called = 0;
		part.tween(mine, 1.0).animate(TestTarget.VALUE, 1.0);
		part.delayCall(() -> called++, 0.5);
		screen.tween(theirs, 1.0).animate(TestTarget.VALUE, 1.0);

		screen.advanceTime(0.25);
		part.timeScale = 0.0; // the part paused, the screen not
		screen.advanceTime(0.25);
		Assert.floatEquals(0.25, mine.value);
		Assert.floatEquals(0.5, theirs.value);

		part.purge(); // every task of the part, and nothing else
		part.timeScale = 1.0;
		screen.advanceTime(0.5);
		Assert.floatEquals(0.25, mine.value);
		Assert.equals(0, called);
		Assert.floatEquals(1.0, theirs.value);
		Assert.isTrue(part.isEmpty);
	}

	public function testRemoveTweensStopsOnlyThatTarget():Void
	{
		var juggler = new Juggler();
		var a = new TestTarget();
		var b = new TestTarget();
		juggler.tween(a, 1.0).animate(TestTarget.VALUE, 1.0);
		juggler.tween(b, 1.0).animate(TestTarget.VALUE, 1.0);
		Assert.isTrue(juggler.containsTweens(a));
		juggler.removeTweens(a);
		Assert.isFalse(juggler.containsTweens(a));
		juggler.advanceTime(1.0);
		Assert.floatEquals(0.0, a.value);
		Assert.floatEquals(1.0, b.value);
	}

	public function testTheLaterTweenWinsAfterAnEarlierOneIsRemoved():Void
	{
		var juggler = new Juggler();
		var target = new TestTarget();
		var gone = juggler.tween(new TestTarget(), 1.0).animate(TestTarget.VALUE, 1.0).handle;
		juggler.tween(target, 1.0).animate(TestTarget.VALUE, 10.0);
		juggler.tween(target, 1.0).animate(TestTarget.VALUE, 20.0);
		juggler.stop(gone); // removal keeps the rest in the order they were added
		juggler.advanceTime(1.0);
		Assert.floatEquals(20.0, target.value);
	}

	public function testOverwriteStopsTheTargetsOtherTweens():Void
	{
		var juggler = new Juggler();
		var target = new TestTarget();
		var first = juggler.tween(target, 1.0).animate(TestTarget.VALUE, 100.0).handle;
		var replacement = new Tween(target, 1.0).animate(TestTarget.VALUE, 10.0).overwrite();
		juggler.add(replacement);
		Assert.isFalse(juggler.isActive(first));
		juggler.advanceTime(1.0);
		Assert.floatEquals(10.0, target.value);
	}

	public function testFollowedByStartsWhenTheFirstCompletes():Void
	{
		var juggler = new Juggler();
		var target = new TestTarget();
		var order:Array<String> = [];
		var first = juggler.tween(target, 1.0).animate(TestTarget.VALUE, 10.0).onComplete(() -> order.push("first"));
		first.followedBy(target, 1.0).animate(TestTarget.VALUE, 0.0).onComplete(() -> order.push("second"));

		juggler.advanceTime(1.0);
		Assert.floatEquals(10.0, target.value);
		juggler.advanceTime(0.5);
		Assert.floatEquals(5.0, target.value);
		juggler.advanceTime(0.5);
		Assert.same(["first", "second"], order);
		Assert.isTrue(juggler.isEmpty);
	}

	public function testStopCompleteFromItsOwnUpdate():Void
	{
		var juggler = new Juggler();
		var target = new TestTarget();
		var completes = 0;
		var updates = 0;
		juggler.tween(target, 1.0).animate(TestTarget.VALUE, 10.0).onUpdate(function(tween)
		{
			updates++;
			if (tween.progress > 0.2 && !tween.finished) tween.stop(true);
		}).onComplete(() -> completes++);

		juggler.advanceTime(0.5);
		juggler.advanceTime(0.5);
		Assert.floatEquals(10.0, target.value);
		Assert.equals(1, completes);
		Assert.equals(2, updates); // the frame's own update, then the one stop(true) makes
		Assert.isTrue(juggler.isEmpty);
	}

	public function testATweenWithNoTargetGivesItsProgress():Void
	{
		var juggler = new Juggler();
		var seen = 0.0;
		juggler.tween(null, 2.0).onUpdate(tween -> seen = tween.value(100.0, 200.0));
		juggler.advanceTime(0.5);
		Assert.floatEquals(125.0, seen);
	}

	public function testDisplayPropertiesAndColour():Void
	{
		var juggler = new Juggler();
		var sprite = new Sprite();
		sprite.alpha = 0.0;
		juggler.tween(sprite, 1.0, Ease.QUAD_IN_OUT).moveTo(100.0, 50.0).fadeTo(1.0).animate(TweenProperty.Z, 4.0);
		var quad = new Quad(10, 10, 0x000000);
		juggler.tween(quad, 1.0).animate(TweenProperty.COLOR, 0x804020);

		juggler.advanceTime(0.5);
		Assert.floatEquals(50.0, sprite.x);
		Assert.floatEquals(0.5, sprite.alpha);
		Assert.floatEquals(2.0, sprite.z);
		Assert.equals(0x402010, quad.color);

		juggler.advanceTime(0.5);
		Assert.floatEquals(100.0, sprite.x);
		Assert.floatEquals(50.0, sprite.y);
		Assert.equals(0x804020, quad.color);
	}

	public function testFromAndFromTo():Void
	{
		var juggler = new Juggler();
		var target = new TestTarget(8.0);
		juggler.tween(target, 1.0).from(TestTarget.VALUE, 0.0);
		Assert.floatEquals(0.0, target.value); // set straight away
		juggler.advanceTime(0.5);
		Assert.floatEquals(4.0, target.value);

		var other = new TestTarget(99.0);
		juggler.tween(other, 1.0).fromTo(TestTarget.VALUE, 10.0, 20.0);
		juggler.advanceTime(0.5);
		Assert.floatEquals(15.0, other.value);
	}

	public function testATypesOwnColourProperty():Void
	{
		var target = new TestTarget();
		target.tint = 0xFF000000;
		var tween = new Tween(target, 1.0).toColor(TestTarget.TINT, 0xFF0000FF);
		tween.advanceTime(1.0);
		Assert.equals(0xFF0000FF, target.tint);
	}

	public function testRepeatCallAndDelayCall():Void
	{
		var juggler = new Juggler();
		var ticks = 0;
		var once = 0;
		var handle = juggler.repeatCall(() -> ticks++, 0.25).handle;
		juggler.delayCall(() -> once++, 0.6);
		juggler.advanceTime(1.0);
		Assert.equals(4, ticks);
		Assert.equals(1, once);
		juggler.stop(handle);
		juggler.advanceTime(1.0);
		Assert.equals(4, ticks);
		Assert.isTrue(juggler.isEmpty);
	}

	public function testATweenMadeWithNewIsNotPooled():Void
	{
		var juggler = new Juggler();
		var target = new TestTarget();
		var mine = new Tween(target, 0.5).animate(TestTarget.VALUE, 1.0);
		juggler.add(mine);
		juggler.advanceTime(0.5);
		Assert.isTrue(mine.finished);
		Assert.equals(target, cast mine.target); // still as it was: not reset into a pool

		var other = juggler.tween(new TestTarget(), 1.0);
		Assert.isFalse(other == mine);
	}

	public function testDomainsPauseTheirOwnTasks():Void
	{
		var scheduler = new Scheduler(new Juggler());
		var game = new TestTarget();
		var menu = new TestTarget();
		scheduler.tween(game, 1.0, Ease.LINEAR, "game").animate(TestTarget.VALUE, 1.0);
		scheduler.tween(menu, 1.0, Ease.LINEAR, "menu").animate(TestTarget.VALUE, 1.0);

		scheduler.domain("game").pause();
		scheduler.advanceTime(0.5);
		Assert.floatEquals(0.0, game.value);
		Assert.floatEquals(0.5, menu.value);

		scheduler.domain("game").resume();
		scheduler.advanceTime(0.5);
		Assert.floatEquals(0.5, game.value);
		Assert.floatEquals(1.0, menu.value);
	}

	public function testASequenceRunsItsStepsInOrder():Void
	{
		var scheduler = new Scheduler(new Juggler());
		var target = new TestTarget();
		var log:Array<String> = [];
		scheduler.sequence()
			.tween(target, 1.0, Ease.LINEAR, t -> t.animate(TestTarget.VALUE, 10.0))
			.call(() -> log.push("moved"))
			.wait(0.5)
			.call(() -> log.push("waited"))
			.onComplete(() -> log.push("done"));

		scheduler.advanceTime(1.0);
		Assert.floatEquals(10.0, target.value);
		Assert.same(["moved"], log);
		scheduler.advanceTime(0.5);
		Assert.same(["moved", "waited", "done"], log);
	}
}
