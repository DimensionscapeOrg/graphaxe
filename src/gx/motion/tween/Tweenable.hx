package gx.motion.tween;

/**
 * Something a {@link Tween} can animate: it reads and writes its numeric properties by {@link TweenProperty} id.
 *
 * Every `DisplayObject` is one. A type of its own (a camera, a song's scroll speed) implements the two methods with a
 * switch over its own ids, and a tween then writes it with one virtual call a frame: no reflection, no closure, nothing
 * boxed.
 */
interface Tweenable
{
	/**
	 * The property's current value.
	 *
	 * @param property The property.
	 * @return Its value; `0` for a property this object doesn't have.
	 */
	function getTweenValue(property:TweenProperty):Float;

	/**
	 * Sets the property.
	 *
	 * @param property The property.
	 * @param value Its new value.
	 */
	function setTweenValue(property:TweenProperty, value:Float):Void;
}
