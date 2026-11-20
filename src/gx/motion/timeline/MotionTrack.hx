package gx.motion.timeline;

/** One property of one object over time: its keys, earliest first. */
class MotionTrack
{
	/** The object's id in whatever the timeline is bound to. */
	public var target:String;
	/** The property's name, as the object lists it (`"y"`, `"alpha"`, `"fadeAmount"`). */
	public var property:String;
	/** What the key values are measured from. */
	public var base:TrackBase;
	public var keys:Array<MotionKey>;

	public function new(target:String, property:String, base:TrackBase = ABSOLUTE, ?keys:Array<MotionKey>)
	{
		this.target = target;
		this.property = property;
		this.base = base;
		this.keys = keys != null ? keys : [];
	}
}
