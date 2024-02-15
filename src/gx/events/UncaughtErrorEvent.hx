package gx.events;

import haxe.Exception;

/**
 * Event dispatched when a Graphaxe runtime catches an otherwise uncaught error.
 */
class UncaughtErrorEvent extends Event
{
	/** Uncaught error event type. */
	public static inline final UNCAUGHT_ERROR:EventType<UncaughtErrorEvent> = "uncaughtError";

	/** Captured exception. */
	public var error(default, null):Exception;

	/** Whether a listener handled the error. */
	public var handled(default, null):Bool = false;

	/** Runtime phase in which the error occurred. */
	public var phase(default, null):UncaughtErrorPhase;

	/**
	 * Creates an uncaught-error event.
	 *
	 * @param error Captured exception.
	 * @param phase Runtime phase in which the error occurred.
	 */
	public function new(error:Exception, phase:UncaughtErrorPhase)
	{
		super(UNCAUGHT_ERROR, false, error, true);
		this.error = error;
		this.phase = phase;
	}

	/** Marks the error as handled. */
	public inline function handle():Void
	{
		handled = true;
	}

	/** Alias for {@link handle}. */
	public override function preventDefault():Void
	{
		handled = true;
		super.preventDefault();
	}
}
