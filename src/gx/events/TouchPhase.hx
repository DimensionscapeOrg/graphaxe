package gx.events;

/** Lifecycle phase of a compatibility touch. */
enum abstract TouchPhase(String) from String to String
{
	/** Touch is hovering without active contact. */
	var HOVER = "hover";

	/** Touch has just begun. */
	var BEGAN = "began";

	/** Touch has moved since the previous frame. */
	var MOVED = "moved";

	/** Touch is active but unchanged this frame. */
	var STATIONARY = "stationary";

	/** Touch ended normally. */
	var ENDED = "ended";

	/** Touch was cancelled by the host system. */
	var CANCELLED = "cancelled";

	/**
	 * Converts a pointer phase into a touch phase.
	 *
	 * @param phase Source pointer phase.
	 * @param cancelled Whether the pointer ended in a cancelled state.
	 * @return The corresponding touch phase.
	 */
	public static inline function fromPointer(phase:PointerPhase, cancelled:Bool = false):TouchPhase
	{
		if (cancelled && phase == PointerPhase.ENDED) return CANCELLED;
		return cast phase;
	}

	/**
	 * @param value Candidate touch phase.
	 * @return `true` when the touch phase is valid.
	 */
	public static inline function isValid(value:TouchPhase):Bool
	{
		return value == HOVER || value == BEGAN || value == MOVED || value == STATIONARY || value == ENDED || value == CANCELLED;
	}

	/**
	 * Converts a touch phase back to the nearest pointer phase.
	 *
	 * @param value Touch phase to convert.
	 * @return The corresponding pointer phase.
	 */
	public static inline function toPointerPhase(value:TouchPhase):PointerPhase
	{
		return value == CANCELLED ? PointerPhase.ENDED : cast value;
	}
}
