package gx.rendering;

import StringTools;

/**
 * Helpers for formatting and coercing FXAA quality presets.
 */
class FXAAQualityTools
{
	public static final DEFAULT:FXAAQuality = FXAAQuality.MEDIUM;

	public static function sanitize(value:FXAAQuality):FXAAQuality
	{
		return value == null ? DEFAULT : value;
	}

	public static function equals(a:FXAAQuality, b:FXAAQuality):Bool
	{
		return Type.enumEq(sanitize(a), sanitize(b));
	}

	public static function getLabel(value:FXAAQuality):String
	{
		return switch (sanitize(value))
		{
			case LOW: "Low";
			case MEDIUM: "Medium";
			case HIGH: "High";
			case ULTRA: "Ultra";
		};
	}

	public static function normalized(value:FXAAQuality):Float
	{
		return switch (sanitize(value))
		{
			case LOW: 0.18;
			case MEDIUM: 0.46;
			case HIGH: 0.74;
			case ULTRA: 1.0;
		};
	}

	public static function toCodeLiteral(value:FXAAQuality):String
	{
		return switch (sanitize(value))
		{
			case LOW: "FXAAQuality.LOW";
			case MEDIUM: "FXAAQuality.MEDIUM";
			case HIGH: "FXAAQuality.HIGH";
			case ULTRA: "FXAAQuality.ULTRA";
		};
	}

	public static function coerceDynamic(value:Dynamic, ?fallback:FXAAQuality):FXAAQuality
	{
		var resolvedFallback = sanitize(fallback);
		if (value == null) return resolvedFallback;

		if (Std.isOfType(value, String))
		{
			var text = StringTools.trim(cast value).toLowerCase();
			return switch (text)
			{
				case "low": FXAAQuality.LOW;
				case "medium", "med", "default": FXAAQuality.MEDIUM;
				case "high": FXAAQuality.HIGH;
				case "ultra", "veryhigh", "max": FXAAQuality.ULTRA;
				default: resolvedFallback;
			};
		}

		if (Std.isOfType(value, Int))
		{
			var intValue:Int = cast value;
			if (intValue <= 4) return FXAAQuality.LOW;
			if (intValue <= 8) return FXAAQuality.MEDIUM;
			if (intValue <= 12) return FXAAQuality.HIGH;
			return FXAAQuality.ULTRA;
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
