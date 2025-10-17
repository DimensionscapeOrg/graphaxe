package gx.ui;

import gx.runtime.GraphaxeRuntime;
import gx.runtime.Window;
import gx.utils.CursorStyle;
#if lime
import lime.ui.MouseCursor as LimeMouseCursor;
#end

/**
 * Global mouse helpers for Graphaxe-managed cursor behavior.
 *
 * `cursor = AUTO` defers to Graphaxe's display-tree hover resolution. Any other value
 * acts as a global override until it is reset back to `AUTO`.
 */
class Mouse
{
	private static var sCursor:MouseCursor = MouseCursor.AUTO;

	/** Global cursor override. Set this back to `AUTO` to resume runtime hover resolution. */
	public static var cursor(get, set):MouseCursor;

	/** Resets the global cursor override back to `AUTO`. */
	public static function reset():Void
	{
		cursor = MouseCursor.AUTO;
	}

	private static inline function get_cursor():MouseCursor
	{
		return sCursor;
	}

	private static function set_cursor(value:MouseCursor):MouseCursor
	{
		sCursor = value != null ? value : MouseCursor.AUTO;
		for (window in Window.windows)
		{
			if (window != null)
			{
				@:privateAccess window.__refreshMouseCursor();
			}
		}
		return sCursor;
	}

	/**
	 * Maps a generic cursor style to the closest Graphaxe mouse cursor.
	 *
	 * @param value The cursor style resolved from display tree hover state.
	 * @return The corresponding Graphaxe mouse cursor value.
	 */
	public static inline function fromCursorStyle(value:CursorStyle):MouseCursor
	{
		return switch (CursorStyle.resolve(value))
		{
			case CursorStyle.POINTER: MouseCursor.POINTER;
			case CursorStyle.CROSSHAIR: MouseCursor.CROSSHAIR;
			case CursorStyle.MOVE: MouseCursor.MOVE;
			case CursorStyle.RESIZE_NESW: MouseCursor.RESIZE_NESW;
			case CursorStyle.RESIZE_NS: MouseCursor.RESIZE_NS;
			case CursorStyle.RESIZE_NWSE: MouseCursor.RESIZE_NWSE;
			case CursorStyle.RESIZE_WE: MouseCursor.RESIZE_WE;
			case CursorStyle.TEXT: MouseCursor.TEXT;
			case CursorStyle.WAIT: MouseCursor.WAIT;
			case CursorStyle.WAIT_ARROW: MouseCursor.WAIT_ARROW;
			default: MouseCursor.DEFAULT;
		};
	}

	@:allow(gx.runtime.Window)
	@:allow(gx._internal.lime.GraphaxeApplication)
	@:allow(gx.compat.openfl.GraphaxeView)
	private static function resolveWindowCursor(runtime:GraphaxeRuntime):MouseCursor
	{
		if (sCursor != null && sCursor != MouseCursor.AUTO)
		{
			return sCursor;
		}

		return fromCursorStyle(runtime != null ? runtime.resolveCursor() : CursorStyle.DEFAULT);
	}

	#if lime
	@:allow(gx.runtime.Window)
	@:allow(gx._internal.lime.GraphaxeApplication)
	@:allow(gx.compat.openfl.GraphaxeView)
	private static function toLimeCursor(value:MouseCursor):LimeMouseCursor
	{
		return switch (value != null ? value : MouseCursor.AUTO)
		{
			case MouseCursor.POINTER: LimeMouseCursor.POINTER;
			case MouseCursor.CROSSHAIR: LimeMouseCursor.CROSSHAIR;
			case MouseCursor.MOVE: LimeMouseCursor.MOVE;
			case MouseCursor.RESIZE_NESW: LimeMouseCursor.RESIZE_NESW;
			case MouseCursor.RESIZE_NS: LimeMouseCursor.RESIZE_NS;
			case MouseCursor.RESIZE_NWSE: LimeMouseCursor.RESIZE_NWSE;
			case MouseCursor.RESIZE_WE: LimeMouseCursor.RESIZE_WE;
			case MouseCursor.TEXT: LimeMouseCursor.TEXT;
			case MouseCursor.WAIT: LimeMouseCursor.WAIT;
			case MouseCursor.WAIT_ARROW: LimeMouseCursor.WAIT_ARROW;
			case MouseCursor.CUSTOM(_, _, _): LimeMouseCursor.CUSTOM;
			default: LimeMouseCursor.DEFAULT;
		};
	}
	#end
}
