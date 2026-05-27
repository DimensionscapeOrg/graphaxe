package gx.tools.profiler.ingest;

/** Call-tree nodes: a node is a name under a parent node (0 is the root). Node ids start at 1. */
@:dox(hide)
class NodeTable
{
	private var parents:Array<Int> = [];
	private var nameIds:Array<Int> = [];
	private var childIndex:Map<String, Int> = new Map();
	private var taken:Int = 0;

	public function new() {}

	public var count(get, never):Int;

	private function get_count():Int
	{
		return parents.length;
	}

	/** @return The node for `nameId` under `parent`, creating it if needed. */
	public function child(parent:Int, nameId:Int):Int
	{
		var key = parent + ":" + nameId;
		var existing = childIndex.get(key);
		if (existing != null) return existing;
		parents.push(parent);
		nameIds.push(nameId);
		var id = parents.length;
		childIndex.set(key, id);
		return id;
	}

	public function parentOf(node:Int):Int
	{
		return node > 0 && node <= parents.length ? parents[node - 1] : 0;
	}

	public function nameOf(node:Int):Int
	{
		return node > 0 && node <= nameIds.length ? nameIds[node - 1] : 0;
	}

	/** @return `[nodeId, parent, nameId]` triples not returned before. */
	public function takeNew():Array<Array<Int>>
	{
		var result:Array<Array<Int>> = [];
		while (taken < parents.length)
		{
			result.push([taken + 1, parents[taken], nameIds[taken]]);
			taken++;
		}
		return result;
	}

	public function snapshot():Array<Array<Int>>
	{
		return [for (index in 0...parents.length) [index + 1, parents[index], nameIds[index]]];
	}
}
