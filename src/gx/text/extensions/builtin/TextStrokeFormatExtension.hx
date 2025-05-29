package gx.text.extensions.builtin;

import gx.text.RichTextFormat;
import gx.text.extensions.format.IntTextFormatExtensionKey;

/**
 * Static helper API for the built-in text-stroke format extension.
 */
class TextStrokeFormatExtension {
	/** The typed format key used for stroke color. */
	public static var COLOR_KEY(default, null):IntTextFormatExtensionKey = new IntTextFormatExtensionKey("textStrokeColor", false, false, true);
	/** The typed format key used for stroke thickness. */
	public static var THICKNESS_KEY(default, null):IntTextFormatExtensionKey = new IntTextFormatExtensionKey("textStrokeThickness", false, false, true);

	/** Returns the stored stroke color, if any. */
	public static inline function getStrokeColor(format:RichTextFormat):Null<Int> {
		return format == null ? null : cast format.getExtensionValue(COLOR_KEY);
	}

	/** Sets the stroke color on a format and returns the same format for chaining. */
	public static inline function setStrokeColor(format:RichTextFormat, value:Null<Int>):RichTextFormat {
		if (format != null) {
			format.setExtensionValue(COLOR_KEY, value);
		}

		return format;
	}

	/** Returns the stored stroke thickness, if any. */
	public static inline function getStrokeThickness(format:RichTextFormat):Null<Int> {
		return format == null ? null : cast format.getExtensionValue(THICKNESS_KEY);
	}

	/** Sets the stroke thickness on a format and returns the same format for chaining. */
	public static inline function setStrokeThickness(format:RichTextFormat, value:Null<Int>):RichTextFormat {
		if (format != null) {
			format.setExtensionValue(THICKNESS_KEY, value != null && value <= 0 ? null : value);
		}

		return format;
	}

	/** Returns `true` when the format should render with a stroke effect. */
	public static inline function hasTextStroke(format:RichTextFormat):Bool {
		var thickness:Null<Int> = getStrokeThickness(format);
		return thickness != null && thickness > 0;
	}

	/** Sets both stroke color and thickness on a format and returns the same format. */
	public static inline function setTextStroke(format:RichTextFormat, color:Null<Int>, thickness:Null<Int>):RichTextFormat {
		setStrokeColor(format, color);
		setStrokeThickness(format, thickness);
		return format;
	}
}
