package gx.motion.scheduler._internal;

class CallNode implements IScheduleNode
{
	public var isComplete(get, never):Bool;

	private var args:Array<Dynamic>;
	private var callback:Dynamic;
	private var completed:Bool = false;

	public function new(callback:Dynamic, ?args:Array<Dynamic>)
	{
		this.callback = callback;
		this.args = args;
	}

	public function advance(deltaSeconds:Float):Float
	{
		if (!completed)
		{
			completed = true;
			ScheduleUtil.invokeCallback(callback, args);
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
