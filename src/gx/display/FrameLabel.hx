package gx.display;

/**
 * Named frame marker inside a {@link Scene} or {@link Timeline}.
 */
class FrameLabel
{
	/** One-based frame index relative to the owning scene. */
	public var frame(default, null):Int;

	/** Label name. */
	public var name(default, null):String;

	/**
	 * Creates a frame label.
	 *
	 * @param name Label name.
	 * @param frame One-based frame index relative to the owning scene.
	 */
	public function new(name:String, frame:Int)
	{
		this.name = name;
		this.frame = frame;
	}
}
