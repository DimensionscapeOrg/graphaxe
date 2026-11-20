package gx.motion.timeline;

/**
 * Motion authored as data, Animate's way: tracks of keys on objects' properties, events where code takes over, and
 * labels to play from. Objects and properties are named, never numbered, so the same document is what Beat Fusion
 * Studio saves and what the game plays. {@link TimelinePlayer} binds it to objects and plays it.
 */
class MotionTimeline
{
	public var tracks:Array<MotionTrack> = [];
	public var events:Array<MotionEvent> = [];
	/** Named times to play from. */
	public var labels:Map<String, Float> = new Map();

	public function new() {}

	/** Seconds to the last key, event or label. */
	public var duration(get, never):Float;

	private function get_duration():Float
	{
		var end = 0.0;
		for (track in tracks) for (key in track.keys) if (key.time > end) end = key.time;
		for (event in events) if (event.time > end) end = event.time;
		for (time in labels) if (time > end) end = time;
		return end;
	}
}
