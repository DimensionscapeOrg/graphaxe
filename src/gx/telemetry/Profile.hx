package gx.telemetry;

/**
 * Named CPU timing zones for the Graphaxe profiler.
 *
 * Register a zone once, keep its id, and wrap work in `begin` and `end`:
 *
 * ```haxe
 * static final ZONE_LAYOUT:Int = Profile.zone("ui.layout");
 *
 * Profile.begin(ZONE_LAYOUT);
 * layoutEverything();
 * Profile.end(ZONE_LAYOUT);
 * ```
 *
 * Zones are recorded on the main thread only, and only while a profiler output is attached. Without
 * `-D telemetry` every function here is empty and inlined, so the calls compile to nothing.
 */
class Profile
{
	#if telemetry
	/** Registers a zone name, or returns the id it already has. Ids start at 1. */
	public static function zone(name:String):Int
	{
		return gx.telemetry._internal.ZoneRecorder.register(name);
	}

	/** Starts a zone. Every `begin` needs a matching `end` with the same id. */
	public static inline function begin(zoneId:Int):Void
	{
		if (gx.telemetry._internal.ZoneRecorder.active) gx.telemetry._internal.ZoneRecorder.begin(zoneId);
	}

	/** Ends the innermost zone, which must have this id. */
	public static inline function end(zoneId:Int):Void
	{
		if (gx.telemetry._internal.ZoneRecorder.active) gx.telemetry._internal.ZoneRecorder.end(zoneId);
	}

	/** Records an instant event (a zone with zero duration). */
	public static inline function mark(zoneId:Int):Void
	{
		if (gx.telemetry._internal.ZoneRecorder.active) gx.telemetry._internal.ZoneRecorder.mark(zoneId);
	}

	/**
	 * Turns CPU sampling off for the calling thread. Call it first thing on a thread you create, unless you want
	 * that thread sampled: in `--profiler-cpu` builds hxcpp samples every thread and keeps the samples until the
	 * thread hands them over, which only the main thread does. Empty in every other build.
	 */
	public static inline function excludeCurrentThread():Void
	{
		#if (cpp && telemetry_cpu)
		gx.telemetry._internal.native.HxcppSampler.excludeCurrentThread();
		#end
	}
	#else
	/** Registers a zone name. Without `-D telemetry` this returns 0 and records nothing. */
	public static inline function zone(name:String):Int
	{
		return 0;
	}

	/** Starts a zone. Empty without `-D telemetry`. */
	public static inline function begin(zoneId:Int):Void {}

	/** Ends a zone. Empty without `-D telemetry`. */
	public static inline function end(zoneId:Int):Void {}

	/** Records an instant event. Empty without `-D telemetry`. */
	public static inline function mark(zoneId:Int):Void {}

	/** Turns CPU sampling off for the calling thread in `--profiler-cpu` builds. Empty without `-D telemetry`. */
	public static inline function excludeCurrentThread():Void {}
	#end
}
