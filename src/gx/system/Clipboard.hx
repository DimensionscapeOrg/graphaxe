package gx.system;

import lime.app.Event;

/**
 * Static wrapper around the host clipboard.
 */
class Clipboard
{
	/** Event dispatched when the clipboard contents change. */
	public static var onUpdate(get, never):Event<Void->Void>;
	/** Plain text clipboard contents. */
	public static var text(get, set):String;

	/** Clears the clipboard text content. */
	public static inline function clear():Void
	{
		text = "";
	}

	/** Returns `true` when the clipboard currently contains non-empty text. */
	public static inline function hasText():Bool
	{
		var value = text;
		return value != null && value.length > 0;
	}

	private static inline function get_onUpdate():Event<Void->Void>
	{
		return lime.system.Clipboard.onUpdate;
	}

	private static inline function get_text():String
	{
		return lime.system.Clipboard.text;
	}

	private static inline function set_text(value:String):String
	{
		return lime.system.Clipboard.text = value;
	}
}
