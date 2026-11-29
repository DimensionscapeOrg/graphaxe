package gx.rendering;

/**
 * How many draws a frame took, and why each was a draw of its own: the reason its batch ended, or what drew itself.
 *
 * `trace(runtime.getBatchEnds())` shows `clip_rect 6, blend_mode 2, frame_end 1`.
 *
 * The passes of filters and the shapes of masks aren't counted, so with those there are more {@link RenderStats.drawCalls}.
 */
class BatchEnds
{
	/** How many there were, for any reason. */
	public var total(default, null):Int = 0;
	private final names:Array<BatchEndReason> = [];
	private final counts:Array<Int> = [];

	public function new() {}

	/** How many there were for `reason`. */
	public function count(reason:BatchEndReason):Int
	{
		var at = names.indexOf(reason);
		return at < 0 ? 0 : counts[at];
	}

	/** Every reason there was, the most frequent first. */
	public function reasons():Array<BatchEndReason>
	{
		var found = [for (at in 0...names.length) if (counts[at] > 0) names[at]];
		found.sort((a, b) -> count(a) != count(b) ? count(b) - count(a) : (a : String) < (b : String) ? -1 : 1);
		return found;
	}

	public function toString():String return [for (reason in reasons()) (reason : String) + " " + count(reason)].join(", ");

	/** Counts `times` more for `reason`. */
	public function add(reason:BatchEndReason, times:Int = 1):Void
	{
		if (times <= 0) return;
		var at = names.indexOf(reason);
		if (at < 0)
		{
			names.push(reason);
			counts.push(times);
		}
		else counts[at] += times;
		total += times;
	}

	/** Adds the counts of another frame. */
	public function addFrom(other:BatchEnds):Void
	{
		for (at in 0...other.names.length) if (other.counts[at] > 0) add(other.names[at], other.counts[at]);
	}

	/** Back to none. The reasons met are kept, so that counting the next frame allocates nothing. */
	public function reset():Void
	{
		for (at in 0...counts.length) counts[at] = 0;
		total = 0;
	}
}
