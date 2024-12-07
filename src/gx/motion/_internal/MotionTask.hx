package gx.motion._internal;

import gx.events.EventDispatcher;
import gx.motion.IAdvanceable;

@:dox(hide)
class MotionTask extends EventDispatcher implements IAdvanceable
{
	/**
	 * Set when the managing juggler removes this task out-of-band (remove/purge),
	 * as opposed to natural completion. Lets a multi-cycle step loop break instead
	 * of re-invoking a callback after the task was cancelled mid-advance.
	 */
	@:allow(gx.motion.Juggler)
	private var cancelled:Bool = false;

	public function new()
	{
		super();
	}

	public function advanceTime(time:Float):Void {}

	@:allow(gx.motion.Juggler)
	private function __advanceManaged(time:Float):Bool
	{
		advanceTime(time);
		return true;
	}

	@:allow(gx.motion.Juggler)
	private function __recycleManaged():Void {}
}
