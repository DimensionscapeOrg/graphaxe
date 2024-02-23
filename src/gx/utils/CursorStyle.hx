package gx.utils;

#if lime
import lime.ui.MouseCursor;
#end

/**
 * Cursor style hints used by display objects and UI helpers.
 */
abstract CursorStyle(String) from String to String
{
	/** Inherit cursor behavior from ancestors/runtime defaults. */
	public static inline final INHERIT:CursorStyle = "inherit";
	/** Default cursor. */
	public static inline final DEFAULT:CursorStyle = "default";
	/** Pointer/hand cursor. */
	public static inline final POINTER:CursorStyle = "pointer";
	/** Crosshair cursor. */
	public static inline final CROSSHAIR:CursorStyle = "crosshair";
	/** Move cursor. */
	public static inline final MOVE:CursorStyle = "move";
	/** North-east / south-west resize cursor. */
	public static inline final RESIZE_NESW:CursorStyle = "resizeNESW";
	/** North / south resize cursor. */
	public static inline final RESIZE_NS:CursorStyle = "resizeNS";
	/** North-west / south-east resize cursor. */
	public static inline final RESIZE_NWSE:CursorStyle = "resizeNWSE";
	/** West / east resize cursor. */
	public static inline final RESIZE_WE:CursorStyle = "resizeWE";
	/** Text/I-beam cursor. */
	public static inline final TEXT:CursorStyle = "text";
	/** Wait/busy cursor. */
	public static inline final WAIT:CursorStyle = "wait";
	/** Wait cursor with arrow fallback. */
	public static inline final WAIT_ARROW:CursorStyle = "waitArrow";

	/** Returns `true` when the value is one of the built-in cursor styles. */
	public static inline function isValid(value:CursorStyle):Bool
	{
		return value == INHERIT
			|| value == DEFAULT
			|| value == POINTER
			|| value == CROSSHAIR
			|| value == MOVE
			|| value == RESIZE_NESW
			|| value == RESIZE_NS
			|| value == RESIZE_NWSE
			|| value == RESIZE_WE
			|| value == TEXT
			|| value == WAIT
			|| value == WAIT_ARROW;
	}

	/** Resolves invalid values back to `INHERIT`. */
	public static inline function resolve(value:CursorStyle):CursorStyle
	{
		return isValid(value) ? value : INHERIT;
	}

	#if lime
	/** Maps a `CursorStyle` to the closest Lime mouse cursor. */
	public static inline function toMouseCursor(value:CursorStyle):MouseCursor
	{
		return switch (resolve(value))
		{
			case POINTER: MouseCursor.POINTER;
			case CROSSHAIR: MouseCursor.CROSSHAIR;
			case MOVE: MouseCursor.MOVE;
			case RESIZE_NESW: MouseCursor.RESIZE_NESW;
			case RESIZE_NS: MouseCursor.RESIZE_NS;
			case RESIZE_NWSE: MouseCursor.RESIZE_NWSE;
			case RESIZE_WE: MouseCursor.RESIZE_WE;
			case TEXT: MouseCursor.TEXT;
			case WAIT: MouseCursor.WAIT;
			case WAIT_ARROW: MouseCursor.WAIT_ARROW;
			default: MouseCursor.DEFAULT;
		};
	}
	#end
}
