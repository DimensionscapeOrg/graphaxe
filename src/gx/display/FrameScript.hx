package gx.display;

/**
 * Script callback associated with a one-based frame index.
 */
class FrameScript
{
	/** One-based frame index at which the script should run. */
	public var frame(default, null):Int;

	/** Script callback invoked with the active movie clip. */
	public var script(default, null):MovieClip->Void;

	/**
	 * Creates a frame script descriptor.
	 *
	 * @param script Callback to invoke.
	 * @param frame One-based frame index at which the callback should run.
	 */
	public function new(script:MovieClip->Void, frame:Int)
	{
		this.script = script;
		this.frame = frame;
	}
}
