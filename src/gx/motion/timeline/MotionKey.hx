package gx.motion.timeline;

/** A key on a track: a value at a time, and the ease of the segment from here to the next key. */
class MotionKey
{
	/** Seconds from the timeline's start. */
	public var time:Float;
	/** The value here, measured as the track's `base` says; `null` for wherever the property is when playback starts. */
	public var value:Null<Float>;
	/** The curve to the next key, by name (`Transitions`: `"expoOut"`, `"quadInOut"`); `"linear"` when not given. */
	public var ease:String;

	public function new(time:Float, ?value:Float, ease:String = "linear")
	{
		this.time = time;
		this.value = value;
		this.ease = ease;
	}
}
