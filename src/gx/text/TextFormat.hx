package gx.text;

import gx.errors.ArgumentError;
import gx.errors.StateError;
import gx.events.Event;
import gx.events.EventDispatcher;
import gx.utils.Align;

/**
 * Shared single-style text format used by {@link TextField}.
 *
 * @event Event.CHANGE Dispatched when any format property changes.
 */
class TextFormat extends EventDispatcher
{
	/** Horizontal paragraph alignment. */
	public var align(get, set):Null<TextAlign>;
	/** Whether bold styling is requested. */
	public var bold(get, set):Null<Bool>;
	/** Text color in `0xRRGGBB` form. */
	public var color(get, set):Null<Int>;
	/** Font source or family name. */
	public var font(get, set):String;
	/** Horizontal alignment alias that maps to {@link align}. */
	public var horizontalAlign(get, set):Align;
	/** Whether italic styling is requested. */
	public var italic(get, set):Null<Bool>;
	/** Whether kerning should be applied when available. */
	public var kerning(get, set):Null<Bool>;
	/** Extra leading between lines. */
	public var leading(get, set):Null<Int>;
	/** Additional spacing between glyphs. */
	public var letterSpacing(get, set):Null<Float>;
	/** Font size in pixels. */
	public var size(get, set):Null<Int>;
	/** Whether underlining is requested. */
	public var underline(get, set):Null<Bool>;
	/** Vertical alignment inside the field bounds. */
	public var verticalAlign(get, set):Align;

	private var _align:Null<TextAlign> = TextAlign.CENTER;
	private var _bold:Null<Bool> = false;
	private var _color:Null<Int>;
	private var _font:String;
	private var _italic:Null<Bool> = false;
	private var _kerning:Null<Bool> = true;
	private var _leading:Null<Int> = 0;
	private var _letterSpacing:Null<Float> = 0.0;
	private var _size:Null<Int>;
	private var _underline:Null<Bool> = false;
	private var _verticalAlign:Align;
	private var _updateDepth:Int = 0;
	private var _updateStart:TextFormat;
	@:allow(gx.text.TextField)
	private var __layoutRevision:Int = 0;

	/**
	 * Creates a text format.
	 *
	 * @param font Font source or family name.
	 * @param size Font size in pixels.
	 * @param color Text color in `0xRRGGBB` form.
	 * @param horizontalAlign Horizontal alignment.
	 * @param verticalAlign Vertical alignment.
	 */
	public function new(font:String = "", size:Null<Float> = 12.0, color:Null<Int> = 0x0, horizontalAlign:Dynamic = Align.CENTER, verticalAlign:Dynamic = Align.CENTER)
	{
		super();
		_font = font;
		_size = normalizeSize(size);
		_color = color;
		_align = normalizeHorizontalAlign(horizontalAlign);
		_verticalAlign = normalizeVerticalAlign(verticalAlign);
	}

	/** @return Deep copy of the format. */
	public function clone():TextFormat
	{
		var clone = new TextFormat();
		clone.copyFrom(this);
		return clone;
	}

	/** Returns `true` when another format has the same simple text styling. */
	public function matches(format:TextFormat):Bool
	{
		if (this == format) return true;
		if (format == null) return false;
		return color == format.color && __matchesLayout(format);
	}

	private function __matchesLayout(format:TextFormat):Bool
	{
		return font == format.font && size == format.size && bold == format.bold
			&& italic == format.italic && underline == format.underline && align == format.align
			&& verticalAlign == format.verticalAlign && kerning == format.kerning
			&& leading == format.leading && letterSpacing == format.letterSpacing;
	}

	/** Begins a nestable format update. CHANGE is deferred until the outermost endUpdate. */
	public function beginUpdate():Void
	{
		if (_updateDepth == 0) _updateStart = clone();
		_updateDepth++;
	}

	/** Commits an update, notifying once for net changes and not at all for restored state. */
	public function endUpdate():Void
	{
		if (_updateDepth == 0) throw new StateError("TextFormat.endUpdate requires beginUpdate.");
		if (--_updateDepth != 0) return;
		var before = _updateStart;
		_updateStart = null;
		if (!matches(before)) __notifyChanged(!__matchesLayout(before));
	}

	/**
	 * Applies grouped edits and always closes this update, including when the callback throws.
	 * Valid edits are committed on error, not rolled back. Do not leave manual nested updates open.
	 */
	public function update(edit:TextFormat->Void):Void
	{
		if (edit == null) throw new ArgumentError("TextFormat.update requires a callback.");
		beginUpdate();
		try { edit(this); }
		catch (error:Dynamic) { endUpdate(); throw error; }
		endUpdate();
	}

	private inline function __notifyChanged(layoutChanged:Bool = true):Void
	{
		if (_updateDepth == 0) {
			if (layoutChanged) __layoutRevision++;
			dispatchEventWith(Event.CHANGE);
		}
	}

	/** Display consumers keep using the committed style while grouped edits are in progress. */
	@:allow(gx.text.TextField)
	private inline function __getCommittedFormat():TextFormat
	{
		return _updateStart != null ? _updateStart : this;
	}

	/**
	 * Copies all format fields from another format. Equivalent state does not dispatch CHANGE.
	 *
	 * @param format Source format.
	 */
	public function copyFrom(format:TextFormat):Void
	{
		if (matches(format)) return;
		var layoutChanged = !__matchesLayout(format);
		_font = format._font;
		_size = format._size;
		_color = format._color;
		_bold = format._bold;
		_italic = format._italic;
		_underline = format._underline;
		_align = format._align;
		_verticalAlign = format._verticalAlign;
		_kerning = format._kerning;
		_leading = format._leading;
		_letterSpacing = format._letterSpacing;
		__notifyChanged(layoutChanged);
	}

	/**
	 * Replaces the core format fields in one call.
	 * Equivalent normalized state does not dispatch CHANGE; validation precedes mutation.
	 *
	 * @param font Font source or family name.
	 * @param size Font size in pixels.
	 * @param color Text color in `0xRRGGBB` form.
	 * @param horizontalAlign Horizontal alignment.
	 * @param verticalAlign Vertical alignment.
	 */
	public function setTo(font:String = "", size:Null<Float> = 12.0, color:Null<Int> = 0x0, horizontalAlign:Dynamic = Align.CENTER, verticalAlign:Dynamic = Align.CENTER):Void
	{
		var nextSize = normalizeSize(size);
		var nextAlign = normalizeHorizontalAlign(horizontalAlign);
		var nextVerticalAlign = normalizeVerticalAlign(verticalAlign);
		if (_font == font && _size == nextSize && _color == color && _align == nextAlign && _verticalAlign == nextVerticalAlign) return;
		var layoutChanged = _font != font || _size != nextSize || _align != nextAlign || _verticalAlign != nextVerticalAlign;
		_font = font;
		_size = nextSize;
		_color = color;
		_align = nextAlign;
		_verticalAlign = nextVerticalAlign;
		__notifyChanged(layoutChanged);
	}

	/**
		Point sizes are whole numbers, as they are in Flash -- but round to
		the nearest rather than toward zero.

		`Std.int` truncates, so every fractional size lost up to a full
		point and always downward: a design asking for 12.5 was set at 12,
		and 11.5 at 11. Type specified in half-points is ordinary in CSS,
		which renders it faithfully, so a port measured against a stylesheet
		came out systematically small at exactly the sizes where a point
		matters most.
	**/
	private static inline function normalizeSize(value:Null<Float>):Null<Int>
	{
		return value == null ? null : Math.round(value);
	}

	private static function normalizeHorizontalAlign(value:Dynamic):TextAlign
	{
		if (value == null) return TextAlign.CENTER;

		if ((value is String))
		{
			return switch (cast(value, String).toLowerCase())
			{
				case "left": TextAlign.LEFT;
				case "right": TextAlign.RIGHT;
				default: TextAlign.CENTER;
			};
		}

		return switch (cast value)
		{
			case Align.LEFT: TextAlign.LEFT;
			case Align.RIGHT: TextAlign.RIGHT;
			default: TextAlign.CENTER;
		};
	}

	private static function normalizeVerticalAlign(value:Dynamic):Align
	{
		if (value == null) return Align.CENTER;

		if ((value is String))
		{
			var stringValue = cast(value, String).toLowerCase();
			if (!Align.isValidVertical(stringValue))
			{
				throw new ArgumentError("Invalid vertical text alignment: " + Std.string(value));
			}
			return stringValue;
		}

		var alignValue:Align = cast value;
		if (!Align.isValidVertical(alignValue))
		{
			throw new ArgumentError("Invalid vertical text alignment: " + Std.string(value));
		}
		return alignValue;
	}

	private function get_font():String
	{
		return _font;
	}

	private function set_font(value:String):String
	{
		if (_font == value) return value;
		_font = value;
		__notifyChanged();
		return value;
	}

	private function get_size():Null<Int>
	{
		return _size;
	}

	private function set_size(value:Null<Int>):Null<Int>
	{
		if (_size == value) return value;
		_size = value;
		__notifyChanged();
		return value;
	}

	private function get_color():Null<Int>
	{
		return _color;
	}

	private function set_color(value:Null<Int>):Null<Int>
	{
		if (_color == value) return value;
		_color = value;
		__notifyChanged(false);
		return value;
	}

	private function get_bold():Null<Bool>
	{
		return _bold;
	}

	private function set_bold(value:Null<Bool>):Null<Bool>
	{
		if (_bold == value) return value;
		_bold = value;
		__notifyChanged();
		return value;
	}

	private function get_italic():Null<Bool>
	{
		return _italic;
	}

	private function set_italic(value:Null<Bool>):Null<Bool>
	{
		if (_italic == value) return value;
		_italic = value;
		__notifyChanged();
		return value;
	}

	private function get_underline():Null<Bool>
	{
		return _underline;
	}

	private function set_underline(value:Null<Bool>):Null<Bool>
	{
		if (_underline == value) return value;
		_underline = value;
		__notifyChanged();
		return value;
	}

	private function get_align():Null<TextAlign>
	{
		return _align;
	}

	private function set_align(value:Null<TextAlign>):Null<TextAlign>
	{
		if (_align == value) return value;
		_align = value;
		__notifyChanged();
		return value;
	}

	private function get_horizontalAlign():Align
	{
		return switch (_align)
		{
			case TextAlign.LEFT: Align.LEFT;
			case TextAlign.RIGHT: Align.RIGHT;
			default: Align.CENTER;
		};
	}

	private function set_horizontalAlign(value:Align):Align
	{
		if (!Align.isValidHorizontal(value))
		{
			throw new ArgumentError("Invalid horizontal text alignment: " + Std.string(value));
		}

		var resolved = normalizeHorizontalAlign(value);
		if (_align == resolved) return value;
		_align = resolved;
		__notifyChanged();
		return value;
	}

	private function get_verticalAlign():Align
	{
		return _verticalAlign;
	}

	private function set_verticalAlign(value:Align):Align
	{
		if (!Align.isValidVertical(value))
		{
			throw new ArgumentError("Invalid vertical text alignment: " + Std.string(value));
		}
		if (_verticalAlign == value) return value;
		_verticalAlign = value;
		__notifyChanged();
		return value;
	}

	private function get_kerning():Null<Bool>
	{
		return _kerning;
	}

	private function set_kerning(value:Null<Bool>):Null<Bool>
	{
		if (_kerning == value) return value;
		_kerning = value;
		__notifyChanged();
		return value;
	}

	private function get_leading():Null<Int>
	{
		return _leading;
	}

	private function set_leading(value:Null<Int>):Null<Int>
	{
		if (_leading == value) return value;
		_leading = value;
		__notifyChanged();
		return value;
	}

	private function get_letterSpacing():Null<Float>
	{
		return _letterSpacing;
	}

	private function set_letterSpacing(value:Null<Float>):Null<Float>
	{
		if (_letterSpacing == value) return value;
		_letterSpacing = value;
		__notifyChanged();
		return value;
	}
}
