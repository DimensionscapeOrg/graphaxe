package gx.filters._internal;

/**
 * Shared helper for emitting GLSL float literals that are valid and identical across targets.
 *
 * `Std.string` on a `Float` is target dependent and can produce scientific notation
 * (e.g. `1e-7`), `NaN`, or `Infinity`, none of which are valid GLSL literals. This helper
 * normalises non-finite values to `0.0` and formats finite values with a fixed number of
 * decimals using a manual builder so the output never uses exponent notation and is the same
 * on every Haxe target.
 */
@:dox(hide)
class GlslFloat
{
	/** Number of fractional digits emitted. High enough to preserve normal shader values. */
	private static inline var DECIMALS:Int = 9;

	/**
	 * Formats a value as a GLSL-safe float literal.
	 *
	 * Non-finite values (NaN, Infinity) are coerced to `0.0`. Finite values are rendered with a
	 * fixed number of fractional digits and never use scientific notation.
	 */
	public static function format(value:Float):String
	{
		if (!Math.isFinite(value))
		{
			value = 0.0;
		}

		var negative = value < 0.0;
		if (negative)
		{
			value = -value;
		}

		var scale = 1.0;
		for (i in 0...DECIMALS)
		{
			scale *= 10.0;
		}

		// Round to the fixed number of decimals, then split into integer and fractional parts.
		var scaled = Math.fround(value * scale);
		if (scaled <= 0.0)
		{
			negative = false;
		}

		var integerPart = Math.ffloor(scaled / scale);
		var fractionalScaled = scaled - integerPart * scale;

		var integerText = Std.string(Std.int(integerPart));

		var fractionalText = Std.string(Std.int(fractionalScaled));
		while (fractionalText.length < DECIMALS)
		{
			fractionalText = "0" + fractionalText;
		}

		var result = integerText + "." + fractionalText;
		return negative ? "-" + result : result;
	}
}
