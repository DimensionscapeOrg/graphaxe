package gx.motion.tween;

/**
 * A property a tween animates, by number.
 *
 * A {@link Tweenable} reads and writes its properties by these ids, so a tween names no property by string and writes
 * through no reflection. The id also says how the property blends (`kind`: a number, an `0xAARRGGBB` colour per
 * channel, or an angle the short way round), so a tween started from data, by a property's name, blends it right.
 * The display and sound properties are below; a type's own get ids from `FIRST_CUSTOM` up from `@:tween` fields.
 */
enum abstract TweenProperty(Int) from Int to Int
{
	var X = 0;
	var Y = 1;
	var ALPHA = 2;
	var SCALE = 3;
	var SCALE_X = 4;
	var SCALE_Y = 5;
	/** Radians, as `DisplayObject.rotation`. */
	var ROTATION = 6;
	var PIVOT_X = 7;
	var PIVOT_Y = 8;
	var SKEW_X = 9;
	var SKEW_Y = 10;
	var WIDTH = 11;
	var HEIGHT = 12;
	/** `0xRRGGBB`, blended per channel. A `Quad`'s colour. */
	var COLOR = 13 | (1 << 24);

	// A Sprite's 3D properties.
	var Z = 14;
	var SCALE_Z = 15;
	var ROTATION_X = 16;
	var ROTATION_Y = 17;
	var ROTATION_Z = 18;
	var PIVOT_Z = 19;
	var FOCAL_LENGTH = 20;

	// A sound's.
	var VOLUME = 21;
	var PITCH = 22;
	var PAN = 23;

	/** The first id free for a type's own properties. */
	var FIRST_CUSTOM = 1000;

	/** No property: what `findTweenProperty` gives for a name it doesn't have. */
	var NONE = -1;

	/** Blends as a number. */
	public static inline var KIND_VALUE:Int = 0;
	/** Blends as an `0xAARRGGBB` colour, per channel. */
	public static inline var KIND_COLOR:Int = 1;
	/** Turns as an angle in radians, the short way round. */
	public static inline var KIND_ANGLE:Int = 2;
	/** Turns as an angle in degrees, the short way round. */
	public static inline var KIND_ANGLE_DEGREES:Int = 3;

	@:noCompletion public static inline var KIND_SHIFT:Int = 24;
	@:noCompletion public static inline var INDEX_MASK:Int = (1 << KIND_SHIFT) - 1;

	/** How the property blends: one of the `KIND_` values. */
	public var kind(get, never):Int;
	/** The property's number apart from its kind. */
	public var index(get, never):Int;

	/** The id of property `index` that blends as `kind`. */
	public static inline function make(index:Int, kind:Int = KIND_VALUE):TweenProperty
	{
		return (kind << KIND_SHIFT) | (index & INDEX_MASK);
	}

	private inline function get_kind():Int
	{
		return this >>> KIND_SHIFT;
	}

	private inline function get_index():Int
	{
		return this & INDEX_MASK;
	}
}
