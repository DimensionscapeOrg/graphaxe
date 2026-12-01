package gx.utils;

/**
 * Lightweight timestamp helpers.
 *
 * `TimeTools` exposes the best timestamp source available on the active target. Despite the
 * historical `HighResolutionTime` name, not every target can provide true high-resolution timing,
 * so the canonical helper now uses a broader name.
 */
class TimeTools
{
	/** Number of milliseconds in one second. */
	public static inline final MILLISECONDS_PER_SECOND:Float = 1000.0;
	/** Number of microseconds in one millisecond. */
	public static inline final MICROSECONDS_PER_MILLISECOND:Float = 1000.0;
	/** Number of microseconds in one second. */
	public static inline final MICROSECONDS_PER_SECOND:Float = 1000000.0;

	/** Returns the current timestamp in seconds. */
	public static inline function nowSeconds():Float
	{
		#if cpp
		return untyped __global__.__time_stamp();
		#elseif (hl || sys)
		return Sys.time();
		#elseif js
		// The browser's fine clock, where that of `Timer` has whole milliseconds, with the same zero as far as can be
		return js.Syntax.code("(performance.now() + (performance.timeOrigin || 0)) / 1000");
		#else
		return haxe.Timer.stamp();
		#end
	}

	/** Returns the current timestamp in milliseconds. */
	public static inline function nowMilliseconds():Float
	{
		return secondsToMilliseconds(nowSeconds());
	}

	/** Returns the current timestamp in microseconds. */
	public static inline function nowMicroseconds():Float
	{
		return secondsToMicroseconds(nowSeconds());
	}

	/** Converts seconds to milliseconds. */
	public static inline function secondsToMilliseconds(seconds:Float):Float
	{
		return seconds * MILLISECONDS_PER_SECOND;
	}

	/** Converts milliseconds to seconds. */
	public static inline function millisecondsToSeconds(milliseconds:Float):Float
	{
		return milliseconds / MILLISECONDS_PER_SECOND;
	}

	/** Converts seconds to microseconds. */
	public static inline function secondsToMicroseconds(seconds:Float):Float
	{
		return seconds * MICROSECONDS_PER_SECOND;
	}

	/** Converts microseconds to seconds. */
	public static inline function microsecondsToSeconds(microseconds:Float):Float
	{
		return microseconds / MICROSECONDS_PER_SECOND;
	}

	/** Converts milliseconds to microseconds. */
	public static inline function millisecondsToMicroseconds(milliseconds:Float):Float
	{
		return milliseconds * MICROSECONDS_PER_MILLISECOND;
	}

	/** Converts microseconds to milliseconds. */
	public static inline function microsecondsToMilliseconds(microseconds:Float):Float
	{
		return microseconds / MICROSECONDS_PER_MILLISECOND;
	}

	/**
	 * Returns elapsed seconds between a prior timestamp and either a supplied end time or `now`.
	 */
	public static inline function elapsedSeconds(startSeconds:Float, ?endSeconds:Float):Float
	{
		var resolvedEnd = endSeconds != null ? endSeconds : nowSeconds();
		return resolvedEnd - startSeconds;
	}

	/**
	 * Returns elapsed milliseconds between a prior seconds timestamp and either a supplied end time
	 * or `now`.
	 */
	public static inline function elapsedMilliseconds(startSeconds:Float, ?endSeconds:Float):Float
	{
		return secondsToMilliseconds(elapsedSeconds(startSeconds, endSeconds));
	}

	/**
	 * Returns elapsed microseconds between a prior seconds timestamp and either a supplied end time
	 * or `now`.
	 */
	public static inline function elapsedMicroseconds(startSeconds:Float, ?endSeconds:Float):Float
	{
		return secondsToMicroseconds(elapsedSeconds(startSeconds, endSeconds));
	}
}
