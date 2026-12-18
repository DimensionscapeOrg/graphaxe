package gx.motion.scheduler;

import gx.motion._internal.MotionTask;
import gx.motion.scheduler._internal.CallNode;
import gx.motion.scheduler._internal.IScheduleNode;
import gx.motion.scheduler._internal.ParallelNode;
import gx.motion.scheduler._internal.SequenceNode;
import gx.motion.scheduler._internal.TweenNode;
import gx.motion.scheduler._internal.WaitNode;
import gx.motion.scheduler._internal.WaitUntilNode;
import gx.motion.tween.Ease;
import gx.motion.tween.Tween;
import gx.motion.tween.Tweenable;

/**
 * Chainable sequence task scheduled inside a {@link TimeDomain}.
 */
class SchedulerSequence extends MotionTask
{
	public var domain(default, null):TimeDomain;
	public var state(default, null):SchedulerTaskState = SchedulerTaskState.PENDING;

	private var completeCallback:Void->Void;
	private var rootNode:SequenceNode;
	private var scheduledWithDomain:Bool;

	public function new(domain:TimeDomain, scheduleWithDomain:Bool = true)
	{
		super();
		this.domain = domain;
		this.scheduledWithDomain = scheduleWithDomain;
		rootNode = new SequenceNode();
		if (scheduleWithDomain && domain != null)
		{
			domain.add(this);
		}
	}

	public function wait(duration:Float):SchedulerSequence
	{
		rootNode.add(new WaitNode(duration));
		return this;
	}

	public function waitUntil(predicate:Void->Bool):SchedulerSequence
	{
		rootNode.add(new WaitUntilNode(predicate));
		return this;
	}

	public function call(callback:Void->Void):SchedulerSequence
	{
		rootNode.add(new CallNode(callback));
		return this;
	}

	public inline function then(callback:Void->Void):SchedulerSequence
	{
		return call(callback);
	}

	/**
	 * A tween, made when the sequence reaches it: `.tween(card, 0.3, Ease.QUAD_OUT, t -> t.animate(ALPHA, 0))`.
	 *
	 * @param target What it animates.
	 * @param duration Seconds.
	 * @param ease The curve.
	 * @param configure Gives the tween its properties.
	 */
	public function tween(target:Tweenable, duration:Float, ease:Ease, configure:Tween->Void):SchedulerSequence
	{
		rootNode.add(new TweenNode(target, duration, ease, configure));
		return this;
	}

	public function parallel(builders:Array<SchedulerSequence->Void>):SchedulerSequence
	{
		if (builders == null || builders.length == 0) return this;

		var branchNodes:Array<IScheduleNode> = [];
		for (builder in builders)
		{
			var branch = detached(domain);
			if (builder != null) builder(branch);
			branchNodes.push(branch.rootNode);
		}
		rootNode.add(new ParallelNode(branchNodes));
		return this;
	}

	public function onComplete(callback:Void->Void):SchedulerSequence
	{
		completeCallback = callback;
		return this;
	}

	public function cancel():SchedulerSequence
	{
		if (state == SchedulerTaskState.COMPLETED || state == SchedulerTaskState.CANCELED) return this;
		rootNode.cancel();
		state = SchedulerTaskState.CANCELED;
		if (scheduledWithDomain && domain != null)
		{
			domain.remove(this);
		}
		return this;
	}

	public var isCanceled(get, never):Bool;
	public var isComplete(get, never):Bool;
	public var isRunning(get, never):Bool;

	public override function advanceTime(time:Float):Void
	{
		if (state == SchedulerTaskState.COMPLETED || state == SchedulerTaskState.CANCELED) return;
		if (state == SchedulerTaskState.PENDING) state = SchedulerTaskState.RUNNING;

		rootNode.advance(time);
		// A step may have cancelled it, which leaves no steps to do
		if (state != SchedulerTaskState.CANCELED && rootNode.isComplete)
		{
			state = SchedulerTaskState.COMPLETED;
			var callback = completeCallback;
			completeCallback = null;
			if (callback != null) callback();
		}
	}

	private function get_isCanceled():Bool
	{
		return state == SchedulerTaskState.CANCELED;
	}

	private function get_isComplete():Bool
	{
		return state == SchedulerTaskState.COMPLETED;
	}

	private function get_isRunning():Bool
	{
		return state == SchedulerTaskState.RUNNING;
	}

	@:allow(gx.motion.Juggler)
	private override function __advanceManaged(time:Float):Bool
	{
		advanceTime(time);
		return state != SchedulerTaskState.COMPLETED && state != SchedulerTaskState.CANCELED;
	}

	@:allow(gx.motion.scheduler.TimeDomain)
	private static function detached(domain:TimeDomain):SchedulerSequence
	{
		return new SchedulerSequence(domain, false);
	}
}
