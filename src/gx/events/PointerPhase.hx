package gx.events;

/** Lifecycle phase of a pointer. */
enum abstract PointerPhase(String) from String to String
{
	/** Pointer is hovering without an active press. */
	var HOVER = "hover";

	/** Pointer has just begun an active press or contact. */
	var BEGAN = "began";

	/** Pointer has moved since the previous frame. */
	var MOVED = "moved";

	/** Pointer is active but unchanged this frame. */
	var STATIONARY = "stationary";

	/** Pointer has ended normally. */
	var ENDED = "ended";

	/** Pointer has been cancelled by the host system. */
	var CANCELLED = "cancelled";
}
