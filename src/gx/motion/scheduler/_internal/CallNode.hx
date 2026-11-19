package gx.motion.scheduler._internal;

class CallNode implements IScheduleNode
{
	public var isComplete(get, never):Bool;

	private var callback:Void->Void;
	private var completed:Bool = false;

	public function new(callback:Void->Void)
	{
		this.callback = callback;
	}

	public function advance(deltaSeconds:Float):Float
	{
		if (!completed)
		{
			completed = true;
			if (callback != null) callback();
		}
		return deltaSeconds;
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
