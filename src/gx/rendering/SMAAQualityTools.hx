package gx.rendering;

import StringTools;

/**
 * Helpers for formatting and coercing SMAA quality presets.
 */
class SMAAQualityTools
{
	public static final DEFAULT:SMAAQuality = SMAAQuality.MEDIUM;
	public static inline var LOCAL_CONTRAST_ADAPTATION_FACTOR:Float = 2.0;

	public static function sanitize(value:SMAAQuality):SMAAQuality
	{
		return value == null ? DEFAULT : value;
	}

	public static function equals(a:SMAAQuality, b:SMAAQuality):Bool
	{
		return Type.enumEq(sanitize(a), sanitize(b));
	}

	public static function getLabel(value:SMAAQuality):String
	{
		return switch (sanitize(value))
		{
			case LOW: "Low";
			case MEDIUM: "Medium";
			case HIGH: "High";
			case ULTRA: "Ultra";
		};
	}

	public static function normalized(value:SMAAQuality):Float
	{
		return switch (sanitize(value))
		{
			case LOW: 0.18;
			case MEDIUM: 0.46;
			case HIGH: 0.74;
			case ULTRA: 1.0;
		};
	}

	public static function getEdgeThreshold(value:SMAAQuality):Float
	{
		return switch (sanitize(value))
		{
			case LOW: 0.15;
			case MEDIUM: 0.10;
			case HIGH: 0.08;
			case ULTRA: 0.05;
		};
	}

	public static inline function getSearchThreshold(value:SMAAQuality):Float
	{
		return getEdgeThreshold(value) * 0.5;
	}

	public static function getMaxSearchSteps(value:SMAAQuality):Int
	{
		return switch (sanitize(value))
		{
			case LOW: 4;
			case MEDIUM: 8;
			case HIGH: 16;
			case ULTRA: 24;
		};
	}

	public static function getSpanScale(value:SMAAQuality):Float
	{
		return switch (sanitize(value))
		{
			case LOW: 0.55;
			case MEDIUM: 0.65;
			case HIGH: 0.75;
			case ULTRA: 0.85;
		};
	}

	public static function toCodeLiteral(value:SMAAQuality):String
	{
		return switch (sanitize(value))
		{
			case LOW: "SMAAQuality.LOW";
			case MEDIUM: "SMAAQuality.MEDIUM";
			case HIGH: "SMAAQuality.HIGH";
			case ULTRA: "SMAAQuality.ULTRA";
		};
	}

	public static function coerceDynamic(value:Dynamic, ?fallback:SMAAQuality):SMAAQuality
	{
		var resolvedFallback = sanitize(fallback);
		if (value == null) return resolvedFallback;

		if (Std.isOfType(value, String))
		{
			var text = StringTools.trim(cast value).toLowerCase();
			return switch (text)
			{
				case "low": SMAAQuality.LOW;
				case "medium", "med", "default": SMAAQuality.MEDIUM;
				case "high": SMAAQuality.HIGH;
				case "ultra", "veryhigh", "max": SMAAQuality.ULTRA;
				default: resolvedFallback;
			};
		}

		if (Std.isOfType(value, Int))
		{
			var intValue:Int = cast value;
			if (intValue <= 4) return SMAAQuality.LOW;
			if (intValue <= 8) return SMAAQuality.MEDIUM;
			if (intValue <= 12) return SMAAQuality.HIGH;
			return SMAAQuality.ULTRA;
		}

		if (Std.isOfType(value, Float))
		{
			return coerceDynamic(Std.int(Math.round(cast value)), resolvedFallback);
		}

		try
		{
			return sanitize(cast value);
		}
		catch (_:Dynamic)
		{
			return resolvedFallback;
		}
	}
}
