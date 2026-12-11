package gx.rendering;

import gx.math.Rectangle;

/**
 * The whole pixels that a clip leaves: every one that has some of it in it. The renderers cut to these, and `Painter` leaves
 * out what is outside them, so both have to count them in the same way.
 */
@:dox(hide)
class ClipPixels
{
	/** Less than this is an error of the arithmetic, and no part of a pixel. */
	private static inline var SLACK:Float = 0.001;
	/** Further out than any target. Two of these apart is still a whole number, where a clip without an end may be larger. */
	private static inline var FAR:Float = 1e9;

	public static inline function left(clip:Rectangle):Int return Math.floor(within(clip.x + SLACK));

	public static inline function top(clip:Rectangle):Int return Math.floor(within(clip.y + SLACK));

	/** The first column after it. */
	public static inline function right(clip:Rectangle):Int return clip.width > 0.0 ? Math.ceil(within(clip.x + clip.width - SLACK)) : left(clip);

	/** The first row after it. */
	public static inline function bottom(clip:Rectangle):Int return clip.height > 0.0 ? Math.ceil(within(clip.y + clip.height - SLACK)) : top(clip);

	private static inline function within(at:Float):Float return at > FAR ? FAR : at < -FAR ? -FAR : at;
}
