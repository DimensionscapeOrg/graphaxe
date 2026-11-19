package gx.motion.scheduler._internal;

import gx.motion.tween.Ease;
import gx.motion.tween.Tween;
import gx.motion.tween.Tweenable;

class TweenNode implements IScheduleNode
{
	public var isComplete(get, never):Bool;

	private var completed:Bool = false;
	private var configureTween:Tween->Void;
	private var duration:Float;
	private var target:Tweenable;
	private var ease:Ease;
	private var tween:Tween;

	public function new(target:Tweenable, duration:Float, ease:Ease, configureTween:Tween->Void)
	{
		this.target = target;
		this.duration = duration;
		this.ease = ease;
		this.configureTween = configureTween;
	}

	public function advance(deltaSeconds:Float):Float
	{
		if (completed) return deltaSeconds;
		if (tween == null)
		{
			// Made when the sequence reaches it, so it starts from the values the steps before it left
			tween = new Tween(target, duration, ease);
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
		if (tween != null && !tween.finished) tween.stop();
		completed = true;
	}

	private function get_isComplete():Bool
	{
		return completed;
	}
}
