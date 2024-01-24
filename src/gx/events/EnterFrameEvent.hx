package gx.events;

/**
 * Event dispatched once per frame before normal update work.
 */
class EnterFrameEvent extends Event
{
	/** Enter-frame event type. */
	public static inline var ENTER_FRAME:EventType<EnterFrameEvent> = cast Event.ENTER_FRAME;

	/** Elapsed time in seconds since the previous frame. */
	public var passedTime(default, null):Float;

	/**
	 * Creates an enter-frame event.
	 *
	 * @param passedTime Elapsed time in seconds since the previous frame.
	 */
	public function new(passedTime:Float)
	{
		super(ENTER_FRAME, false, passedTime);
		this.passedTime = passedTime;
	}

	@:allow(gx.display.Stage)
	private function resetTo(passedTime:Float):EnterFrameEvent
	{
		reset(ENTER_FRAME, false, passedTime);
		this.passedTime = passedTime;
		return this;
	}
}
