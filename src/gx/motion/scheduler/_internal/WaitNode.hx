package gx.motion.scheduler._internal;

class WaitNode implements IScheduleNode
{
	public var isComplete(get, never):Bool;

	private var completed:Bool = false;
	private var remainingTime:Float;

	public function new(duration:Float)
	{
		remainingTime = duration > 0.0 ? duration : 0.0;
		completed = remainingTime == 0.0;
	}

	public function advance(deltaSeconds:Float):Float
	{
		if (completed) return deltaSeconds;
		if (deltaSeconds <= 0.0) return 0.0;
		if (deltaSeconds >= remainingTime)
		{
			var leftover = deltaSeconds - remainingTime;
			remainingTime = 0.0;
			completed = true;
			return leftover;
		}

		remainingTime -= deltaSeconds;
		return 0.0;
	}

	public function cancel():Void
	{
		remainingTime = 0.0;
		completed = true;
	}

	private function get_isComplete():Bool
	{
		return completed;
	}
}
