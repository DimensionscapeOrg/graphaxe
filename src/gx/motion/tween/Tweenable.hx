package gx.motion.tween;

/**
 * Something a {@link Tween} can animate: it reads and writes its numeric properties by {@link TweenProperty} id, and
 * finds and lists them by name for an editor and for timelines saved as data.
 *
 * Every `DisplayObject` and `AudioVoice` is one. A type of its own marks its fields `@:tween` and implements this:
 * {@link gx.motion.tween.macros.TweenableMacro} writes the ids and all four methods, so a tween writes it with one
 * virtual call a frame (no reflection, no closure, nothing boxed) and an editor sees its properties by name:
 *
 * ```haxe
 * class Camera implements Tweenable
 * {
 * 	@:tween public var zoom:Float = 1;
 * }
 * juggler.tween(camera, 0.5, Ease.QUAD_OUT).animate(Camera.ZOOM, 1.2);
 * ```
 */
@:autoBuild(gx.motion.tween.macros.TweenableMacro.build())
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

	/**
	 * The id of the property named `name`, as a timeline saved by name refers to it.
	 *
	 * @param name The field's name (`"alpha"`, `"fadeAmount"`).
	 * @return Its id, or `TweenProperty.NONE`.
	 */
	function findTweenProperty(name:String):TweenProperty;

	/**
	 * Adds every tweenable property, the parent class's first, for an inspector to show.
	 *
	 * @param into Where to add them.
	 */
	function listTweenProperties(into:Array<TweenPropertyInfo>):Void;
}
