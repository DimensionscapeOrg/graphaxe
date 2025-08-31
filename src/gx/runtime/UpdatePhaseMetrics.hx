package gx.runtime;

/**
 * Aggregated timing and workload counters for the last update phase.
 */
class UpdatePhaseMetrics
{
	/** Total update time in microseconds. */
	public var totalUs:Float = 0.0;

	/** Time spent advancing the shared juggler in microseconds. */
	public var jugglerUs:Float = 0.0;

	/** Time spent dispatching `ENTER_FRAME` listeners in microseconds. */
	public var enterFrameUs:Float = 0.0;

	/** Time spent advancing movie clips in microseconds. */
	public var movieClipUs:Float = 0.0;

	/** Number of `ENTER_FRAME` listeners advanced during the update. */
	public var enterFrameListenerCount:Int = 0;

	/** Number of movie clips advanced during the update. */
	public var movieClipCount:Int = 0;

	/** Number of offscreen render passes recorded during the frame. */
	public var offscreenPassCount:Int = 0;

	/** Number of draw calls performed by offscreen render passes during the frame. */
	public var offscreenDrawCallCount:Int = 0;

	/** Creates an empty metrics snapshot. */
	public function new() {}

	/** Resets all counters to their default values. */
	public function reset():Void
	{
		totalUs = 0.0;
		jugglerUs = 0.0;
		enterFrameUs = 0.0;
		movieClipUs = 0.0;
		enterFrameListenerCount = 0;
		movieClipCount = 0;
		offscreenPassCount = 0;
		offscreenDrawCallCount = 0;
	}

	/**
	 * Copies metric values from another snapshot.
	 *
	 * @param other The source metrics snapshot.
	 */
	public function copyFrom(other:UpdatePhaseMetrics):Void
	{
		totalUs = other.totalUs;
		jugglerUs = other.jugglerUs;
		enterFrameUs = other.enterFrameUs;
		movieClipUs = other.movieClipUs;
		enterFrameListenerCount = other.enterFrameListenerCount;
		movieClipCount = other.movieClipCount;
		offscreenPassCount = other.offscreenPassCount;
		offscreenDrawCallCount = other.offscreenDrawCallCount;
	}
}
