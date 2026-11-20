package gx.motion.timeline;

/** A name the timeline calls out when its playhead reaches `time`: where code takes over ("cameraSettled", "left"). */
class MotionEvent
{
	public var time:Float;
	public var name:String;

	public function new(time:Float, name:String)
	{
		this.time = time;
		this.name = name;
	}
}
