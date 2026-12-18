package cases.motion;

import gx.errors.ArgumentError;
import gx.motion.IAdvanceable;
import gx.motion.Juggler;
import gx.motion.scheduler.SchedulerSequence;
import gx.motion.scheduler.SchedulerTaskState;
import gx.motion.scheduler.TimeDomain;
import gx.motion.scheduler.TimeDomainID;
import gx.motion.scheduler.TimeDomainMode;
import gx.motion.tween.BezierEasing;
import gx.motion.tween.Transitions;
import utest.Assert;
import utest.Test;

class MotionSchedulingTest extends Test
{
	public function testBezierEasingAndTransitionsProduceExpectedCurves():Void
	{
		var linear = BezierEasing.create(0.0, 0.0, 1.0, 1.0);
		var ease = BezierEasing.create(0.25, 0.1, 0.25, 1.0);
		var linearTransition = Transitions.getTransition(Transitions.LINEAR);
		var easeIn = Transitions.getTransition(Transitions.EASE_IN);
		var easeOut = Transitions.getTransition(Transitions.EASE_OUT);
		var customCalls:Array<Float> = [];

		Assert.floatEquals(0.0, linear(0.0));
		Assert.floatEquals(0.25, linear(0.25));
		Assert.floatEquals(1.0, linear(1.0));
		Assert.floatEquals(0.0, ease(0.0));
		Assert.floatEquals(1.0, ease(1.0));
		var midpoint = ease(0.5);
		Assert.isTrue(midpoint > 0.0);
		Assert.isTrue(midpoint < 1.0);

		Assert.floatEquals(0.25, linearTransition(0.25));
		Assert.floatEquals(0.125, easeIn(0.5));
		Assert.floatEquals(0.875, easeOut(0.5));
		Assert.isNull(Transitions.getTransition("missing"));

		Transitions.register("customStep", function(ratio:Float)
		{
			customCalls.push(ratio);
			return ratio < 0.5 ? 0.0 : 1.0;
		});
		var custom = Transitions.getTransition("customStep");
		Assert.floatEquals(0.0, custom(0.25));
		Assert.floatEquals(1.0, custom(0.75));
		Assert.same([0.25, 0.75], customCalls);

		var threw = false;
		try
		{
			BezierEasing.create(-0.1, 0.0, 0.5, 1.0);
		}
		catch (error:ArgumentError)
		{
			threw = error.message.indexOf("range [0, 1]") >= 0;
		}
		Assert.isTrue(threw);
	}

	public function testASequenceCancelledByAStepIsCancelled():Void
	{
		var domain = new TimeDomain("test", new Juggler()), log:Array<String> = [], sequence:SchedulerSequence = null;
		sequence = domain.sequence().wait(0.5).call(function()
		{
			log.push("step");
			sequence.cancel();
		}).call(() -> log.push("next")).onComplete(() -> log.push("complete"));
		for (_ in 0...4) domain.advanceTime(0.25);
		Assert.same(["step"], log);
		Assert.isTrue(sequence.isCanceled);
		Assert.isFalse(sequence.isComplete);
	}

	public function testMotionIdentifiersAndAdvanceableContractStayStable():Void
	{
		var recorder = new RecordingAdvanceable();

		Assert.equals("shared", new TimeDomainID(null));
		Assert.equals("shared", new TimeDomainID(""));
		Assert.equals("ui", new TimeDomainID("ui"));
		Assert.equals("pending", SchedulerTaskState.PENDING);
		Assert.equals("running", SchedulerTaskState.RUNNING);
		Assert.equals("completed", SchedulerTaskState.COMPLETED);
		Assert.equals("canceled", SchedulerTaskState.CANCELED);
		Assert.equals("VARIABLE", Type.enumConstructor(TimeDomainMode.VARIABLE));
		Assert.equals("FIXED", Type.enumConstructor(TimeDomainMode.FIXED));

		recorder.advanceTime(0.25);
		recorder.advanceTime(0.5);
		Assert.same([0.25, 0.5], recorder.advances);
	}
}

private class RecordingAdvanceable implements IAdvanceable
{
	public var advances:Array<Float> = [];

	public function new() {}

	public function advanceTime(time:Float):Void
	{
		advances.push(time);
	}
}
