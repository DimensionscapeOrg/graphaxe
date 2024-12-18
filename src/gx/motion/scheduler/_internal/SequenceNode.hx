package gx.motion.scheduler._internal;

class SequenceNode implements IScheduleNode
{
	public var isComplete(get, never):Bool;

	private var completed:Bool = false;
	private var nodes:Array<IScheduleNode> = [];
	private var nodeIndex:Int = 0;

	public function new() {}

	public function add(node:IScheduleNode):Void
	{
		if (node == null) return;
		nodes.push(node);
		completed = false;
	}

	public function advance(deltaSeconds:Float):Float
	{
		if (completed) return deltaSeconds;
		if (nodes.length == 0)
		{
			completed = true;
			return deltaSeconds;
		}

		var remaining = deltaSeconds;
		var safety = 0;
		while (nodeIndex < nodes.length)
		{
			var node = nodes[nodeIndex];
			remaining = node.advance(remaining);
			if (!node.isComplete)
			{
				return 0.0;
			}

			nodeIndex++;
			safety++;
			if (safety > nodes.length + 4)
			{
				break;
			}
		}

		completed = nodeIndex >= nodes.length;
		return completed ? remaining : 0.0;
	}

	public function cancel():Void
	{
		for (index in nodeIndex...nodes.length)
		{
			var node = nodes[index];
			if (node != null) node.cancel();
		}
		nodeIndex = nodes.length;
		completed = true;
	}

	private function get_isComplete():Bool
	{
		return completed;
	}
}
