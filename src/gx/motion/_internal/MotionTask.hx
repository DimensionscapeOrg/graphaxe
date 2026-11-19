package gx.motion._internal;

import gx.motion.IAdvanceable;
import gx.motion.Juggler;
import gx.motion.MotionHandle;
import gx.motion.tween.Tweenable;

/**
 * A pooled task a {@link Juggler} runs: a tween, a delayed call or a sequence. The juggler keeps its place on the task
 * itself, so adding, removing and finding one hashes nothing.
 */
@:dox(hide)
class MotionTask implements IAdvanceable
{
	/** The juggler running this task, or `null`. */
	@:allow(gx.motion.Juggler)
	private var juggler:Juggler;
	/** Index in the juggler's running list. */
	@:allow(gx.motion.Juggler)
	private var index:Int = -1;
	/** Index in the juggler's handle slots. */
	@:allow(gx.motion.Juggler)
	private var slot:Int = -1;
	@:allow(gx.motion.Juggler)
	private var generation:Int = 0;

	/**
	 * Set when the task was removed rather than finishing, so a step that is mid-way through several cycles stops
	 * instead of calling back for a task no longer running.
	 */
	@:allow(gx.motion.Juggler)
	private var cancelled:Bool = false;

	/** A number the caller groups tasks by, for {@link Juggler.removeTagged}; `0` is none. */
	public var tag:Int = 0;

	/** This task's handle while a juggler runs it; `NONE` otherwise. Keep this, not the task, to stop it later. */
	public var handle(get, never):MotionHandle;

	public function new() {}

	public function advanceTime(time:Float):Void {}

	private function get_handle():MotionHandle
	{
		return juggler != null ? MotionHandle.make(slot, generation) : MotionHandle.NONE;
	}

	/** Advances the task; `false` once it has finished. */
	@:allow(gx.motion.Juggler)
	private function __advanceManaged(time:Float):Bool
	{
		advanceTime(time);
		return true;
	}

	/** What the task animates, for {@link Juggler.removeTweens}; `null` for one that animates nothing. */
	@:allow(gx.motion.Juggler)
	private function __target():Tweenable
	{
		return null;
	}

	/** The task to start when this one finishes, or `null`. */
	@:allow(gx.motion.Juggler)
	private function __next():MotionTask
	{
		return null;
	}

	/** Whether adding this task removes the other tweens of its target. */
	@:allow(gx.motion.Juggler)
	private function __overwrites():Bool
	{
		return false;
	}

	/** Returns the task to its pool. Called by the juggler once nothing is running it. */
	@:allow(gx.motion.Juggler)
	private function __recycleManaged():Void {}
}
