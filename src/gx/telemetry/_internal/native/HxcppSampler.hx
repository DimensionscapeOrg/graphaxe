#if (cpp && telemetry && telemetry_cpu)
package gx.telemetry._internal.native;

import gx.telemetry._internal.PrimaryRuntime;
import gx.telemetry._internal.TelemetryRouter;
import gx.telemetry._internal.link.ProfilerLink;
import gx.telemetry._internal.link.ProfilerWire;
import gx.telemetry._internal.link.TupleChunker;
import gx.utils.TimeTools;

/**
 * Drains hxcpp's built-in sampler on the main thread once per frame and streams it to the companion.
 *
 * With `HXCPP_TELEMETRY`, hxcpp samples every Haxe thread from the moment it starts and keeps the samples until
 * that thread stashes them. The main thread is therefore stashed every frame whether or not a profiler is
 * listening; otherwise its memory would grow for the life of the app.
 */
@:dox(hide)
class HxcppSampler
{
	private static var started:Bool = false;
	private static var threadId:Int = 0;
	private static var epoch:Int = 0;
	private static var reader:HxcppTelemetryReader;
	private static var resendHookAdded:Bool = false;
	private static var skipFrameSamples:Bool = false;

	// Every name of the current epoch (index = native id - 1) and how many the companion has.
	private static var nativeNames:Array<String>;
	private static var sentNameCount:Int = 0;

	// Allocation stack definitions of the current epoch, flat, and how much of them the companion has.
	private static var stackDefs:Array<Int>;
	private static var stackDefCount:Int = 0;
	private static var sentStackInts:Int = 0;
	private static var sentStackCount:Int = 0;

	private static var allocationsEnabledOnce:Bool = false;
	private static var allocationsPaused:Bool = false;
	private static var ownWorkActive:Bool = false;
	private static var ownWorkPaused:Bool = false;

	/** Turns sampling off for the calling thread, so a thread that never stashes cannot pile up samples. */
	public static function excludeCurrentThread():Void
	{
		HxcppTelemetryReader.start(false, false);
	}

	/**
	 * Called once per frame on the main thread. Always stashes and dumps (bounded memory); sends only when the
	 * link is up, CPU sampling is on, and `router` is the primary runtime's.
	 */
	public static function collect(link:ProfilerLink, router:TelemetryRouter, frame:Int):Void
	{
		ensureStarted(link);
		if (!reader.stashAndRead(threadId)) return;
		for (name in reader.names) nativeNames.push(name);
		if (allocationsEnabledOnce) collectStackDefs();
		if (skipFrameSamples)
		{
			// hxcpp gives the first sample after a (re)start every tick since its clock thread began, which would
			// pin seconds of time on whatever ran first. Drop that frame's samples (names are kept).
			skipFrameSamples = false;
			return;
		}

		if (link == null || !link.isConnected() || !link.cpuSampling || router == null || PrimaryRuntime.owner != router) return;
		var uplink = link.uplink();
		if (sentNameCount < nativeNames.length)
		{
			uplink.nativeNames(epoch, sentNameCount + 1, nativeNames.slice(sentNameCount));
			sentNameCount = nativeNames.length;
		}
		var currentEpoch = epoch;
		TupleChunker.forEachChunk(reader.samples, ProfilerWire.MAX_CALL_INTS, TupleChunker.sampleTupleLength,
			chunk -> uplink.nativeSamples(currentEpoch, chunk));
		var truncated = 0;
		if (allocationsEnabledOnce && !allocationsPaused)
		{
			sendStackDefs(link);
			var data = reader.allocations;
			if (data.length > ProfilerWire.MAX_ALLOC_INTS_PER_FRAME)
			{
				truncated = data.length - ProfilerWire.MAX_ALLOC_INTS_PER_FRAME;
				data = data.slice(0, ProfilerWire.MAX_ALLOC_INTS_PER_FRAME);
			}
			truncated += TupleChunker.forEachChunk(data, ProfilerWire.MAX_CALL_INTS, TupleChunker.allocationTupleLength,
				chunk -> uplink.nativeAllocations(currentEpoch, chunk));
		}
		uplink.nativeFrameEnd(epoch, router.runtimeId, frame, TimeTools.nowMicroseconds(), threadId, reader.gcTimeUs, reader.gcOverheadUs, truncated);
	}

	/**
	 * Applies the companion's allocation option. Call it outside `beginOwnWork`/`endOwnWork`: switching tracking
	 * on restarts hxcpp's telemetry object, which would lose a pause taken on the old one.
	 */
	public static function applyOptions(link:ProfilerLink):Void
	{
		ensureStarted(link);
		if (link != null && !ownWorkActive) applyAllocationOption(link.allocationTracking || allocationsFromEnvironment);
	}

	/**
	 * `GRAPHAXE_PROFILER_ALLOCATIONS=1` tracks allocations from the start, as the viewer's Allocations option does, for
	 * runs with nobody at the viewer (a scripted session recorded into the companion's trace).
	 */
	static final allocationsFromEnvironment:Bool = Sys.getEnv("GRAPHAXE_PROFILER_ALLOCATIONS") == "1";

	/**
	 * Stops tracking allocations while the profiler does its own per-frame work (encoding records, copying
	 * samples, link I/O), which would otherwise be most of what allocation tracking reports.
	 */
	public static function beginOwnWork():Void
	{
		if (ownWorkActive) return;
		ownWorkActive = true;
		ownWorkPaused = allocationsEnabledOnce && !allocationsPaused;
		if (ownWorkPaused) HxcppTelemetryReader.setAllocationsPaused(true);
	}

	public static function endOwnWork():Void
	{
		if (!ownWorkActive) return;
		ownWorkActive = false;
		if (ownWorkPaused) HxcppTelemetryReader.setAllocationsPaused(false);
		ownWorkPaused = false;
	}

	/** After a (re)connection the companion may be new: send every name and stack definition again. */
	public static function resendAll():Void
	{
		sentNameCount = 0;
		sentStackInts = 0;
		sentStackCount = 0;
	}

	private static function ensureStarted(link:ProfilerLink):Void
	{
		if (!started)
		{
			started = true;
			reader = new HxcppTelemetryReader();
			// Replaces the sampler hxcpp made when the thread started, and frees what it collected so far.
			threadId = HxcppTelemetryReader.start(true, false);
			startEpoch();
		}
		if (!resendHookAdded && link != null)
		{
			resendHookAdded = true;
			link.onEveryConnect(resendAll);
		}
	}

	private static function startEpoch():Void
	{
		epoch++;
		skipFrameSamples = true;
		nativeNames = [];
		stackDefs = [];
		stackDefCount = 0;
		resendAll();
	}

	/**
	 * Allocation tracking can be switched on once by restarting telemetry; after that it is only paused and
	 * resumed. Restarting again would delete the telemetry object that hxcpp's global allocation map still
	 * points to, and the next collection would use a deleted pointer.
	 */
	private static function applyAllocationOption(wanted:Bool):Void
	{
		if (wanted)
		{
			if (!allocationsEnabledOnce)
			{
				allocationsEnabledOnce = true;
				threadId = HxcppTelemetryReader.start(true, true);
				startEpoch();
			}
			else if (allocationsPaused)
			{
				HxcppTelemetryReader.setAllocationsPaused(false);
				allocationsPaused = false;
			}
		}
		else if (allocationsEnabledOnce && !allocationsPaused)
		{
			HxcppTelemetryReader.setAllocationsPaused(true);
			allocationsPaused = true;
		}
	}

	private static function collectStackDefs():Void
	{
		var stacks = reader.stacks;
		if (stacks.length == 0) return;
		var index = 0;
		while (index < stacks.length)
		{
			var count = stacks[index];
			if (count < 0 || index + count + 1 > stacks.length) break;
			for (offset in 0...count + 1) stackDefs.push(stacks[index + offset]);
			stackDefCount++;
			index += count + 1;
		}
	}

	private static function sendStackDefs(link:ProfilerLink):Void
	{
		if (sentStackInts >= stackDefs.length) return;
		var uplink = link.uplink();
		var currentEpoch = epoch;
		var pending = stackDefs.slice(sentStackInts);
		var firstStackId = sentStackCount;
		TupleChunker.forEachChunk(pending, ProfilerWire.MAX_CALL_INTS, TupleChunker.stackTupleLength, function(chunk:Array<Int>):Void
		{
			uplink.nativeAllocStacks(currentEpoch, firstStackId, chunk);
			var index = 0;
			while (index < chunk.length)
			{
				index += chunk[index] + 1;
				firstStackId++;
			}
		});
		sentStackInts = stackDefs.length;
		sentStackCount = stackDefCount;
	}
}
#end
