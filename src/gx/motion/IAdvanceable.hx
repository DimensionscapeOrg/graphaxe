package gx.motion;

/**
 * Interface for objects advanced over time by a {@link Juggler}.
 */
interface IAdvanceable
{
	/**
	 * Advances the object by a time delta.
	 *
	 * @param time Seconds to advance.
	 */
	function advanceTime(time:Float):Void;
}
