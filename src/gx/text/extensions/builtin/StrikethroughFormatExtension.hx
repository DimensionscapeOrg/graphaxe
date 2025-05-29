package gx.text.extensions.builtin;

import gx.text.RichTextFormat;
import gx.text.extensions.format.BoolTextFormatExtensionKey;

/**
 * Static helper API for the built-in strikethrough format extension.
 *
 * This keeps strikethrough opt-in for plain `RichTextField` usage while still allowing internal
 * HTML parsing paths to reuse the same stored value.
 */
class StrikethroughFormatExtension {
	/** The typed format key used to store strikethrough state. */
	public static var KEY(default, null):BoolTextFormatExtensionKey = new BoolTextFormatExtensionKey("strikethrough", false, false, true);

	/** Returns the strikethrough value currently stored on a format. */
	public static inline function getStrikethrough(format:RichTextFormat):Null<Bool> {
		if (format == null) {
			return null;
		}

		var internalValue:Null<Bool> = @:privateAccess format.__strikethrough;
		if (internalValue != null) {
			return internalValue;
		}

		return cast format.getExtensionValue(KEY);
	}

	/** Sets the strikethrough value on a format and returns the same format for chaining. */
	public static inline function setStrikethrough(format:RichTextFormat, value:Null<Bool>):RichTextFormat {
		if (format != null) {
			@:privateAccess format.__strikethrough = value;
			format.setExtensionValue(KEY, value);
		}

		return format;
	}
}
