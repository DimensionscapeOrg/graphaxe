package gx.utils;

/**
 * Immutable ARGB color value with helpers for channel extraction and composition.
 */
abstract Color(Int) from Int to Int
{
	/** Pure white (`0xFFFFFF`). */
	public static inline final WHITE:Color = 0xFFFFFF;
	/** Light gray (`0xC0C0C0`). */
	public static inline final SILVER:Color = 0xC0C0C0;
	/** Mid gray (`0x808080`). */
	public static inline final GRAY:Color = 0x808080;
	/** Pure black (`0x000000`). */
	public static inline final BLACK:Color = 0x000000;
	/** Pure red (`0xFF0000`). */
	public static inline final RED:Color = 0xFF0000;
	/** Dark red (`0x800000`). */
	public static inline final MAROON:Color = 0x800000;
	/** Pure yellow (`0xFFFF00`). */
	public static inline final YELLOW:Color = 0xFFFF00;
	/** Dark yellow (`0x808000`). */
	public static inline final OLIVE:Color = 0x808000;
	/** Pure green (`0x00FF00`). */
	public static inline final LIME:Color = 0x00FF00;
	/** Dark green (`0x008000`). */
	public static inline final GREEN:Color = 0x008000;
	/** Cyan (`0x00FFFF`). */
	public static inline final AQUA:Color = 0x00FFFF;
	/** Dark cyan (`0x008080`). */
	public static inline final TEAL:Color = 0x008080;
	/** Pure blue (`0x0000FF`). */
	public static inline final BLUE:Color = 0x0000FF;
	/** Dark blue (`0x000080`). */
	public static inline final NAVY:Color = 0x000080;
	/** Magenta (`0xFF00FF`). */
	public static inline final FUCHSIA:Color = 0xFF00FF;
	/** Dark magenta (`0x800080`). */
	public static inline final PURPLE:Color = 0x800080;

	/** Alpha channel in the range `0..255`. */
	public var alpha(get, never):Int;
	/** Red channel in the range `0..255`. */
	public var red(get, never):Int;
	/** Green channel in the range `0..255`. */
	public var green(get, never):Int;
	/** Blue channel in the range `0..255`. */
	public var blue(get, never):Int;

	/**
	 * Creates a color from a packed integer value.
	 *
	 * @param value Packed ARGB or RGB integer value.
	 */
	public inline function new(value:Int)
	{
		this = value;
	}

	/**
	 * Returns the alpha channel from a packed color.
	 *
	 * @param color The color to read.
	 * @return The alpha channel in the range `0..255`.
	 */
	public static inline function getAlpha(color:Color):Int
	{
		return (color >> 24) & 0xFF;
	}

	/**
	 * Returns the red channel from a packed color.
	 *
	 * @param color The color to read.
	 * @return The red channel in the range `0..255`.
	 */
	public static inline function getRed(color:Color):Int
	{
		return (color >> 16) & 0xFF;
	}

	/**
	 * Returns the green channel from a packed color.
	 *
	 * @param color The color to read.
	 * @return The green channel in the range `0..255`.
	 */
	public static inline function getGreen(color:Color):Int
	{
		return (color >> 8) & 0xFF;
	}

	/**
	 * Returns the blue channel from a packed color.
	 *
	 * @param color The color to read.
	 * @return The blue channel in the range `0..255`.
	 */
	public static inline function getBlue(color:Color):Int
	{
		return color & 0xFF;
	}

	/**
	 * Returns a copy of the color with a replaced alpha channel.
	 *
	 * @param color The source color.
	 * @param alpha The new alpha channel in the range `0..255`.
	 * @return The updated packed color.
	 */
	public static inline function setAlpha(color:Color, alpha:Int):Color
	{
		return cast ((color & 0x00FFFFFF) | ((alpha & 0xFF) << 24));
	}

	/**
	 * Returns a copy of the color with a replaced red channel.
	 *
	 * @param color The source color.
	 * @param red The new red channel in the range `0..255`.
	 * @return The updated packed color.
	 */
	public static inline function setRed(color:Color, red:Int):Color
	{
		return cast ((color & 0xFF00FFFF) | ((red & 0xFF) << 16));
	}

	/**
	 * Returns a copy of the color with a replaced green channel.
	 *
	 * @param color The source color.
	 * @param green The new green channel in the range `0..255`.
	 * @return The updated packed color.
	 */
	public static inline function setGreen(color:Color, green:Int):Color
	{
		return cast ((color & 0xFFFF00FF) | ((green & 0xFF) << 8));
	}

	/**
	 * Returns a copy of the color with a replaced blue channel.
	 *
	 * @param color The source color.
	 * @param blue The new blue channel in the range `0..255`.
	 * @return The updated packed color.
	 */
	public static inline function setBlue(color:Color, blue:Int):Color
	{
		return cast ((color & 0xFFFFFF00) | (blue & 0xFF));
	}

	/**
	 * Creates an opaque RGB color.
	 *
	 * @param red Red channel in the range `0..255`.
	 * @param green Green channel in the range `0..255`.
	 * @param blue Blue channel in the range `0..255`.
	 * @return The packed color value.
	 */
	public static inline function rgb(red:Int, green:Int, blue:Int):Color
	{
		return cast ((red << 16) | (green << 8) | blue);
	}

	/**
	 * Creates a packed ARGB color.
	 *
	 * @param alpha Alpha channel in the range `0..255`.
	 * @param red Red channel in the range `0..255`.
	 * @param green Green channel in the range `0..255`.
	 * @param blue Blue channel in the range `0..255`.
	 * @return The packed color value.
	 */
	public static inline function argb(alpha:Int, red:Int, green:Int, blue:Int):Color
	{
		return cast ((alpha << 24) | (red << 16) | (green << 8) | blue);
	}

	/**
	 * Linearly interpolates between two packed colors.
	 *
	 * @param startColor The start color used for `ratio = 0`.
	 * @param endColor The end color used for `ratio = 1`.
	 * @param ratio Interpolation amount, typically in the range `0..1`.
	 * @return The blended color.
	 */
	public static function interpolate(startColor:Color, endColor:Color, ratio:Float):Color
	{
		var startA = (startColor >> 24) & 0xFF;
		var startR = (startColor >> 16) & 0xFF;
		var startG = (startColor >> 8) & 0xFF;
		var startB = startColor & 0xFF;
		var endA = (endColor >> 24) & 0xFF;
		var endR = (endColor >> 16) & 0xFF;
		var endG = (endColor >> 8) & 0xFF;
		var endB = endColor & 0xFF;
		return argb(
			Std.int(startA + (endA - startA) * ratio),
			Std.int(startR + (endR - startR) * ratio),
			Std.int(startG + (endG - startG) * ratio),
			Std.int(startB + (endB - startB) * ratio)
		);
	}

	/**
	 * Returns a copy of this color with a replaced alpha channel.
	 *
	 * @param alpha The new alpha channel in the range `0..255`.
	 * @return The updated color.
	 */
	public inline function withAlpha(alpha:Int):Color
	{
		return setAlpha(this, alpha);
	}

	/**
	 * Returns a copy of this color with a replaced red channel.
	 *
	 * @param red The new red channel in the range `0..255`.
	 * @return The updated color.
	 */
	public inline function withRed(red:Int):Color
	{
		return setRed(this, red);
	}

	/**
	 * Returns a copy of this color with a replaced green channel.
	 *
	 * @param green The new green channel in the range `0..255`.
	 * @return The updated color.
	 */
	public inline function withGreen(green:Int):Color
	{
		return setGreen(this, green);
	}

	/**
	 * Returns a copy of this color with a replaced blue channel.
	 *
	 * @param blue The new blue channel in the range `0..255`.
	 * @return The updated color.
	 */
	public inline function withBlue(blue:Int):Color
	{
		return setBlue(this, blue);
	}

	private inline function get_alpha():Int
	{
		return (this >> 24) & 0xFF;
	}

	private inline function get_red():Int
	{
		return (this >> 16) & 0xFF;
	}

	private inline function get_green():Int
	{
		return (this >> 8) & 0xFF;
	}

	private inline function get_blue():Int
	{
		return this & 0xFF;
	}
}
