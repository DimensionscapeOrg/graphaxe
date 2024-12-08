package gx.motion.scheduler;

import gx.events.Event;
import gx.motion._internal.MotionTask;
import gx.motion.scheduler._internal.CallNode;
import gx.motion.scheduler._internal.IScheduleNode;
import gx.motion.scheduler._internal.ParallelNode;
import gx.motion.scheduler._internal.SequenceNode;
import gx.motion.scheduler._internal.TweenNode;
import gx.motion.scheduler._internal.WaitNode;
import gx.motion.scheduler._internal.WaitUntilNode;
import gx.motion.scheduler._internal.ScheduleUtil;
import gx.motion.tween.Tween;

/**
 * Chainable sequence task scheduled inside a {@link TimeDomain}.
 */
class SchedulerSequence extends MotionTask
{
	public var domain(default, null):TimeDomain;
	public var state(default, null):SchedulerTaskState = SchedulerTaskState.PENDING;

	private var completeArgs:Array<Dynamic>;
	private var completeCallback:Dynamic;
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

	public function call(callback:Dynamic, ?args:Array<Dynamic>):SchedulerSequence
	{
		rootNode.add(new CallNode(callback, args));
		return this;
	}

	public inline function then(callback:Dynamic, ?args:Array<Dynamic>):SchedulerSequence
	{
		return call(callback, args);
	}

	public function tween(target:Dynamic, duration:Float, ?configureTween:Tween->Void, ?transition:Dynamic):SchedulerSequence
	{
		rootNode.add(new TweenNode(target, duration, configureTween, transition));
		return this;
	}

	public function to(target:Dynamic, duration:Float, properties:Dynamic, ?transition:Dynamic):SchedulerSequence
	{
		return tween(target, duration, function(tween)
		{
			tween.configure(properties);
		}, transition);
	}

	public function from(target:Dynamic, duration:Float, properties:Dynamic, ?transition:Dynamic):SchedulerSequence
	{
		return tween(target, duration, function(tween)
		{
			tween.startAt(properties);
		}, transition);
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

	public function onComplete(callback:Dynamic, ?args:Array<Dynamic>):SchedulerSequence
	{
		completeCallback = callback;
		completeArgs = args;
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
		if (rootNode.isComplete)
		{
			state = SchedulerTaskState.COMPLETED;
			dispatchEventWith(Event.COMPLETE);
			ScheduleUtil.invokeCallback(completeCallback, completeArgs);
			completeCallback = null;
			completeArgs = null;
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
