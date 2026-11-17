package gx.text.extensions.builtin;

import gx.text.RichTextFormat;
import gx.text.extensions.format.IntTextFormatExtensionKey;

/**
 * Static helper API for the built-in text-stroke format extension.
 *
 * A field draws its text's stroke by itself (see `TextStrokeDecorationExtension`). A thickness of 0 is an explicit "no
 * stroke": applied over text that has one (`setTextFormat`), it takes the stroke off. `null` leaves the stroke unset,
 * so applying it keeps whatever stroke the text had.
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

	/**
	 * Sets the stroke thickness on a format and returns the same format for chaining: 0 or less is an explicit "no
	 * stroke" (stored as 0, so applying the format takes a stroke off), `null` unsets it.
	 */
	public static inline function setStrokeThickness(format:RichTextFormat, value:Null<Int>):RichTextFormat {
		if (format != null) {
			format.setExtensionValue(THICKNESS_KEY, value != null && value <= 0 ? 0 : value);
		}

		return format;
	}

	/** Returns `true` when the format should render with a stroke effect. */
	public static inline function hasTextStroke(format:RichTextFormat):Bool {
		var thickness:Null<Int> = getStrokeThickness(format);
		return thickness != null && thickness > 0;
	}

	/**
	 * Sets both stroke color and thickness on a format and returns the same format. A `null` or non-positive thickness
	 * is "no stroke": stored explicitly, so applying the format over stroked text takes the stroke off.
	 */
	public static inline function setTextStroke(format:RichTextFormat, color:Null<Int>, thickness:Null<Int>):RichTextFormat {
		setStrokeColor(format, color);
		setStrokeThickness(format, thickness == null ? 0 : thickness);
		return format;
	}
}
