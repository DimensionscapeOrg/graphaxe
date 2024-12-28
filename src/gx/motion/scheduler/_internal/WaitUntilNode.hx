package gx.motion.scheduler._internal;

import gx.errors.ArgumentError;

class WaitUntilNode implements IScheduleNode
{
	public var isComplete(get, never):Bool;

	private var completed:Bool = false;
	private var predicate:Void->Bool;

	public function new(predicate:Void->Bool)
	{
		if (predicate == null) throw new ArgumentError("predicate must not be null");
		this.predicate = predicate;
	}

	public function advance(deltaSeconds:Float):Float
	{
		if (completed) return deltaSeconds;
		if (predicate())
		{
			completed = true;
			return deltaSeconds;
		}
		return 0.0;
	}

	public function cancel():Void
	{
		completed = true;
	}

	private function get_isComplete():Bool
	{
		return completed;
	}
}
