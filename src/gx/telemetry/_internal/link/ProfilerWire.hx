package gx.telemetry._internal.link;

/**
 * Constants shared by the profiled app and the profiler companion.
 *
 * Constants only, with no define guard: unused, it costs nothing, and the companion (which does not
 * define `telemetry`) can use it.
 */
@:dox(hide)
class ProfilerWire
{
	public static inline final PROTOCOL:Int = 1;
	public static inline final DEFAULT_TCP_PORT:Int = 17455;
	public static inline final DEFAULT_WS_PORT:Int = 17456;
	public static inline final DEFAULT_WS_PATH:String = "/profiler";
	/** Largest NDJSON text sent in one `records` call. Stays well under WebSocket's 1 MiB message limit. */
	public static inline final MAX_CALL_CHARS:Int = 262144;
	/** Largest Int array sent in one call (512 KiB of payload). */
	public static inline final MAX_CALL_INTS:Int = 131072;
	public static inline final MAX_ZONES_PER_FRAME:Int = 4096;
	/**
	 * Allocation data above this many Ints in one frame is dropped and counted as truncated: about 200,000
	 * allocations, or 500,000 collections (one GC). Allocation tracking is only offered by the compiled
	 * companion, which keeps up with this.
	 */
	public static inline final MAX_ALLOC_INTS_PER_FRAME:Int = 1048576;
	public static inline final LINK_STATS_INTERVAL_FRAMES:Int = 60;
}
