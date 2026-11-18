package gx.events;

/** Runtime phase associated with an uncaught error. */
enum abstract UncaughtErrorPhase(String) from String to String
{
	/** Error during runtime startup or root creation. */
	public static inline final STARTUP:UncaughtErrorPhase = "startup";

	/** Error during the update phase. */
	public static inline final UPDATE:UncaughtErrorPhase = "update";

	/** Error during the render phase. */
	public static inline final RENDER:UncaughtErrorPhase = "render";

	/** Error during input dispatch or processing. */
	public static inline final INPUT:UncaughtErrorPhase = "input";

	/** Error during resize or viewport application. */
	public static inline final RESIZE:UncaughtErrorPhase = "resize";

	/** Error during render-context restoration. */
	public static inline final CONTEXT_RESTORE:UncaughtErrorPhase = "contextRestore";
	/** Error while abandoning resources after host graphics loss. */
	public static inline final CONTEXT_LOSS:UncaughtErrorPhase = "contextLoss";

	/**
		Error thrown by host code outside the runtime's own phases (a `haxe.Timer` callback, a Lime event the runtime
		doesn't route), caught where the host's event loop would otherwise let it go unreported.
	**/
	public static inline final HOST:UncaughtErrorPhase = "host";
}
