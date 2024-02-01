package gx.events;

/** Device category that produced a pointer event. */
enum abstract PointerDeviceType(String) from String to String
{
	/** Unknown or backend-specific pointer type. */
	var UNKNOWN = "unknown";

	/** Mouse pointer. */
	var MOUSE = "mouse";

	/** Touch pointer. */
	var TOUCH = "touch";

	/** Stylus or pen pointer. */
	var PEN = "pen";
}
