package gx.motion.scheduler._internal;

interface IScheduleNode
{
	var isComplete(get, never):Bool;

	function advance(deltaSeconds:Float):Float;

	function cancel():Void;
}
