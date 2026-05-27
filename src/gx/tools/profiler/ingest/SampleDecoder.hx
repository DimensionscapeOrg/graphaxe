package gx.tools.profiler.ingest;

/**
 * Turns hxcpp sample tuples into call-tree weights.
 *
 * A tuple is `[depth, nameId x depth (outermost first), ticks]`. The ticks go to the innermost node. A sample
 * with an empty Haxe stack is time spent outside Haxe code, and goes to the `(outside haxe)` root.
 */
@:dox(hide)
class SampleDecoder
{
	public static inline final OUTSIDE_HAXE:String = "(outside haxe)";

	/** @return The number of malformed Ints at the end of `samples` (0 when everything decoded). */
	public static function decode(samples:Array<Int>, names:NameTable, nodes:NodeTable, weights:Map<Int, Int>):Int
	{
		if (samples == null) return 0;
		var index = 0;
		while (index < samples.length)
		{
			var depth = samples[index];
			if (depth < 0 || index + depth + 2 > samples.length) return samples.length - index;
			var node = 0;
			if (depth == 0)
			{
				node = nodes.child(0, names.intern(OUTSIDE_HAXE));
			}
			else
			{
				for (offset in 0...depth) node = nodes.child(node, names.viewerId(samples[index + 1 + offset]));
			}
			var ticks = samples[index + depth + 1];
			var current = weights.get(node);
			weights.set(node, (current != null ? current : 0) + ticks);
			index += depth + 2;
		}
		return 0;
	}
}
