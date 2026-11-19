package gx.motion;

/**
 * A number naming one tween or delayed call in its {@link Juggler}, safe to keep after the task is gone.
 *
 * Tasks are pooled: once a tween finishes, the same object may be running someone else's tween, so a reference kept
 * past the end can stop the wrong one. A handle can't: it carries the task's slot and a generation that changes each
 * time the slot is reused, so a stale handle names nothing and {@link Juggler.stop} on it does nothing. `NONE` names
 * nothing ever.
 */
enum abstract MotionHandle(Int) from Int to Int
{
	var NONE = 0;

	@:noCompletion public static inline var SLOT_BITS:Int = 16;
	@:noCompletion public static inline var SLOT_MASK:Int = (1 << SLOT_BITS) - 1;
	/** Generations run 1 to this and start again; never 0, so a handle is never `NONE`. */
	@:noCompletion public static inline var GENERATION_MAX:Int = (1 << (31 - SLOT_BITS)) - 1;

	@:noCompletion public static inline function make(slot:Int, generation:Int):MotionHandle
	{
		return (generation << SLOT_BITS) | slot;
	}

	public var slot(get, never):Int;
	public var generation(get, never):Int;

	private inline function get_slot():Int
	{
		return this & SLOT_MASK;
	}

	private inline function get_generation():Int
	{
		return this >>> SLOT_BITS;
	}
}
