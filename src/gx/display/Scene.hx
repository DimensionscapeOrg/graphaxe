package gx.display;

/**
 * Lightweight timeline-scene metadata used by animation assets.
 */
class Scene
{
	/** Sorted frame labels that fall within the scene. */
	public var labels(default, null):Array<FrameLabel>;

	/** Scene name. */
	public var name(default, null):String;

	/** Number of frames covered by the scene. */
	public var numFrames(default, null):Int;

	/**
	 * Creates a scene descriptor.
	 *
	 * @param name Scene name. `null` becomes an empty string.
	 * @param labels Optional labels contained by the scene.
	 * @param numFrames Number of frames covered by the scene. Values below `1` clamp to `1`.
	 */
	public function new(name:String, ?labels:Array<FrameLabel>, numFrames:Int = 1)
	{
		this.name = name != null ? name : "";
		this.numFrames = numFrames > 0 ? numFrames : 1;
		this.labels = labels != null ? labels.copy() : [];
		this.labels.sort(function(left:FrameLabel, right:FrameLabel):Int
		{
			if (left.frame < right.frame) return -1;
			if (left.frame > right.frame) return 1;
			return 0;
		});
	}
}
