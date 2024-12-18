package gx.motion.scheduler._internal;

class ParallelNode implements IScheduleNode
{
	public var isComplete(get, never):Bool;

	private var completed:Bool = false;
	private var nodes:Array<IScheduleNode>;

	public function new(nodes:Array<IScheduleNode>)
	{
		this.nodes = nodes != null ? nodes : [];
		completed = this.nodes.length == 0;
	}

	public function advance(deltaSeconds:Float):Float
	{
		if (completed) return deltaSeconds;

		var allComplete = true;
		var minimumLeftover = deltaSeconds;
		for (node in nodes)
		{
			if (node == null) continue;
			var leftover = node.isComplete ? deltaSeconds : node.advance(deltaSeconds);
			if (!node.isComplete)
			{
				allComplete = false;
			}
			else if (leftover < minimumLeftover)
			{
				minimumLeftover = leftover;
			}
		}

		completed = allComplete;
		return completed ? minimumLeftover : 0.0;
	}

	public function cancel():Void
	{
		for (node in nodes)
		{
			if (node != null) node.cancel();
		}
		completed = true;
	}

	private function get_isComplete():Bool
	{
		return completed;
	}
}
