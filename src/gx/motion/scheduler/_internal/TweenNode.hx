package gx.motion.scheduler._internal;

import gx.errors.ArgumentError;
import gx.motion.tween.Tween;

class TweenNode implements IScheduleNode
{
	public var isComplete(get, never):Bool;

	private var completed:Bool = false;
	private var configureTween:Tween->Void;
	private var duration:Float;
	private var target:Dynamic;
	private var transition:Dynamic;
	private var tween:Tween;

	public function new(target:Dynamic, duration:Float, ?configureTween:Tween->Void, ?transition:Dynamic)
	{
		if (target == null) throw new ArgumentError("target must not be null");
		this.target = target;
		this.duration = duration;
		this.configureTween = configureTween;
		this.transition = transition;
	}

	public function advance(deltaSeconds:Float):Float
	{
		if (completed) return deltaSeconds;
		if (tween == null)
		{
			tween = new Tween(target, duration, transition);
			if (configureTween != null) configureTween(tween);
		}

		var previousTime = tween.currentTime;
		tween.advanceTime(deltaSeconds);
		if (tween.finished || tween.isComplete)
		{
			completed = true;
			var leftover = previousTime + deltaSeconds - tween.duration;
			return leftover > 0.0 ? leftover : 0.0;
		}
		return 0.0;
	}

	public function cancel():Void
	{
		if (tween != null && !tween.finished)
		{
			tween.cancel();
		}
		completed = true;
	}

	private function get_isComplete():Bool
	{
		return completed;
	}
}
