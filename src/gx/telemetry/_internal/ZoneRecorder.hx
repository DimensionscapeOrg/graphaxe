#if telemetry
package gx.telemetry._internal;

import gx.telemetry._internal.link.ProfilerWire;
import gx.utils.TimeTools;

/**
 * Process-wide recorder behind `gx.telemetry.Profile`.
 *
 * Main thread only. Imports nothing but `TimeTools` and `ProfilerWire`, so it compiles without Lime.
 *
 * Object storage is created on first use rather than in static initializers: `Profile.zone` can run from
 * another class's static initializer, and static initialization order across classes is not guaranteed.
 */
@:dox(hide)
class ZoneRecorder
{
	public static inline final MAX_DEPTH:Int = 64;
	public static inline final NAME_REFRESH_PAYLOADS:Int = 120;

	/** True while the primary runtime has an active sink. Checked before every begin and end. */
	public static var active(default, null):Bool = false;

	private static var names:Array<String>;
	private static var idsByName:Map<String, Int>;
	private static var sentNameCount:Int = 0;

	private static var openIds:Array<Int>;
	private static var openStartUs:Array<Float>;
	// Flat zone events, 4 Ints each: zoneId, depth, startOffsetUs, durationUs. Reused across frames.
	private static var events:Array<Int>;
	private static var eventCount:Int = 0;
	private static var frameStartUs:Float = 0.0;
	private static var mismatches:Int = 0;
	private static var dropped:Int = 0;
	private static var overflowDepth:Int = 0;
	// Payloads left during which an end on an empty stack is forgiven. The payload is taken inside the
	// telemetry zone, so the zones open at activation close just after the first take: two are needed.
	private static var activationGrace:Int = 0;
	private static var payloadsSinceNames:Int = 0;

	#if (telemetry_debug && target.threaded)
	private static var mainThread:sys.thread.Thread;
	#end

	/** Registers a zone name, or returns the id it already has. Ids start at 1; an empty name gives 0. */
	public static function register(name:String):Int
	{
		if (name == null || name.length == 0) return 0;
		ensureStorage();
		var existing = idsByName.get(name);
		if (existing != null) return existing;
		names.push(name);
		var id = names.length;
		idsByName.set(name, id);
		return id;
	}

	public static function begin(zoneId:Int):Void
	{
		if (zoneId <= 0) return;
		checkThread();
		ensureStorage();
		if (openIds.length >= MAX_DEPTH)
		{
			overflowDepth++;
			dropped++;
			return;
		}
		openIds.push(zoneId);
		openStartUs.push(TimeTools.nowMicroseconds());
	}

	public static function end(zoneId:Int):Void
	{
		if (zoneId <= 0) return;
		checkThread();
		ensureStorage();
		if (overflowDepth > 0)
		{
			overflowDepth--;
			return;
		}
		var top = openIds.length - 1;
		if (top < 0)
		{
			// Zones begun before recording switched on end during the activation frame; those are not errors.
			if (activationGrace == 0) mismatches++;
			return;
		}
		var nowUs = TimeTools.nowMicroseconds();
		if (openIds[top] != zoneId)
		{
			mismatches++;
			var index = openIds.lastIndexOf(zoneId);
			if (index < 0) return;
			while (openIds.length - 1 > index) closeTop(nowUs);
		}
		closeTop(nowUs);
	}

	/** Records an instant event (a zone with zero duration) at the current depth. */
	public static function mark(zoneId:Int):Void
	{
		if (zoneId <= 0) return;
		checkThread();
		ensureStorage();
		writeEvent(zoneId, openIds.length, TimeTools.nowMicroseconds(), 0.0);
	}

	/**
	 * Returns the `zones/frame` payload for everything recorded since the previous call, then starts a new frame.
	 * Zones that are still open stay open and are reported in the frame in which they end.
	 */
	public static function takeFramePayload():Dynamic
	{
		ensureStorage();
		var zones:Array<Array<Int>> = [];
		for (index in 0...eventCount)
		{
			var base = index * 4;
			zones.push([events[base], events[base + 1], events[base + 2], events[base + 3]]);
		}
		// Every NAME_REFRESH_PAYLOADS payloads, send all names again so a viewer that joined late can label zones.
		if (++payloadsSinceNames >= NAME_REFRESH_PAYLOADS)
		{
			payloadsSinceNames = 0;
			sentNameCount = 0;
		}
		var newNames:Array<Array<Dynamic>> = [];
		while (sentNameCount < names.length)
		{
			newNames.push([sentNameCount + 1, names[sentNameCount]]);
			sentNameCount++;
		}
		var payload = {
			frameStartTsUs: frameStartUs,
			names: newNames,
			zones: zones,
			mismatches: mismatches,
			dropped: dropped
		};
		eventCount = 0;
		mismatches = 0;
		dropped = 0;
		if (activationGrace > 0) activationGrace--;
		frameStartUs = TimeTools.nowMicroseconds();
		return payload;
	}

	/** Makes the next payload carry every zone name again (after a reconnect or an owner change). */
	public static function resendNames():Void
	{
		sentNameCount = 0;
		payloadsSinceNames = 0;
	}

	public static function setActive(value:Bool):Void
	{
		if (value == active) return;
		active = value;
		if (!value) return;
		ensureStorage();
		openIds.resize(0);
		openStartUs.resize(0);
		eventCount = 0;
		overflowDepth = 0;
		activationGrace = 2;
		frameStartUs = TimeTools.nowMicroseconds();
		resendNames();
		#if (telemetry_debug && target.threaded)
		mainThread = sys.thread.Thread.current();
		#end
	}

	private static function closeTop(nowUs:Float):Void
	{
		var zoneId = openIds.pop();
		var startUs = openStartUs.pop();
		writeEvent(zoneId, openIds.length, startUs, nowUs - startUs);
	}

	private static function writeEvent(zoneId:Int, depth:Int, startUs:Float, durationUs:Float):Void
	{
		if (eventCount >= ProfilerWire.MAX_ZONES_PER_FRAME)
		{
			dropped++;
			return;
		}
		var base = eventCount * 4;
		events[base] = zoneId;
		events[base + 1] = depth;
		events[base + 2] = Std.int(startUs - frameStartUs);
		events[base + 3] = Std.int(durationUs);
		eventCount++;
	}

	private static inline function ensureStorage():Void
	{
		if (names == null)
		{
			names = [];
			idsByName = new Map();
			openIds = [];
			openStartUs = [];
			events = [];
		}
	}

	private static inline function checkThread():Void
	{
		#if (telemetry_debug && target.threaded)
		if (mainThread != null && sys.thread.Thread.current() != mainThread)
		{
			throw "gx.telemetry.Profile zones must be used on the main thread.";
		}
		#end
	}
}
#end
