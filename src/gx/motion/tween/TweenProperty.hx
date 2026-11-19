package gx.motion.tween;

/**
 * A property a tween animates, by number.
 *
 * A {@link Tweenable} reads and writes its properties by these ids, so a tween names no property by string and writes
 * through no reflection. The display properties are below; a type of its own gives its properties ids from
 * {@link TweenProperty.FIRST_CUSTOM} up, in an enum abstract of its own that converts to `TweenProperty`.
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
	var COLOR = 13;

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
}
