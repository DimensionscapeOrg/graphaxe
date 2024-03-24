package gx.rendering;

import StringTools;

/**
 * Helpers for validating, formatting, and serializing antialiasing modes.
 */
class AntialiasModeTools
{
	/** Returns a sanitized mode with resolved FXAA quality presets. */
	public static function sanitize(value:AntialiasMode):AntialiasMode
	{
		if (value == null) return AntialiasMode.OFF;
		return switch (value)
		{
			case OFF:
				AntialiasMode.OFF;
			case FXAA(quality):
				AntialiasMode.FXAA(FXAAQualityTools.sanitize(quality));
			case SMAA(quality):
				AntialiasMode.SMAA(SMAAQualityTools.sanitize(quality));
			case MSAA(samples):
				sanitizeMsaaSamples(samples);
		};
	}

	/** Returns `true` when the mode represents a known antialiasing configuration. */
	public static inline function isValid(value:AntialiasMode):Bool
	{
		return value != null;
	}

	/** Returns `true` when the mode inserts a presentation AA pass. */
	public static function isEnabled(value:AntialiasMode):Bool
	{
		return switch (sanitize(value))
		{
			case OFF:
				false;
			case FXAA(_), SMAA(_), MSAA(_):
				true;
		};
	}

	/** Returns a user-facing label for the mode. */
	public static function getLabel(value:AntialiasMode):String
	{
		return switch (sanitize(value))
		{
			case OFF:
				"Off";
			case FXAA(quality):
				"FXAA " + FXAAQualityTools.getLabel(quality);
			case SMAA(quality):
				"SMAA " + SMAAQualityTools.getLabel(quality);
			case MSAA(samples):
				"MSAA " + samples + "x";
		};
	}

	/** Returns the FXAA quality for the mode or the default quality when disabled / non-FXAA. */
	public static function getFXAAQuality(value:AntialiasMode):FXAAQuality
	{
		return switch (sanitize(value))
		{
			case FXAA(quality):
				quality;
			case OFF, SMAA(_), MSAA(_):
				FXAAQualityTools.DEFAULT;
		};
	}

	/** Returns the SMAA quality for the mode or the default quality when disabled / non-SMAA. */
	public static function getSMAAQuality(value:AntialiasMode):SMAAQuality
	{
		return switch (sanitize(value))
		{
			case SMAA(quality):
				quality;
			case OFF, FXAA(_), MSAA(_):
				SMAAQualityTools.DEFAULT;
		};
	}

	/** Returns the MSAA sample count for the mode or `0` when disabled / non-MSAA. */
	public static function getMSAASamples(value:AntialiasMode):Int
	{
		return switch (sanitize(value))
		{
			case MSAA(samples):
				samples;
			case OFF, FXAA(_), SMAA(_):
				0;
		};
	}

	/** Returns a stable equality result for enum values with payloads. */
	public static function equals(a:AntialiasMode, b:AntialiasMode):Bool
	{
		var left = sanitize(a);
		var right = sanitize(b);
		return Type.enumEq(left, right);
	}

	/** Converts a mode into generated Haxe source for build-time config output. */
	public static function toCodeLiteral(value:AntialiasMode):String
	{
		return switch (sanitize(value))
		{
			case OFF:
				"AntialiasMode.OFF";
			case FXAA(quality):
				"AntialiasMode.FXAA(" + FXAAQualityTools.toCodeLiteral(quality) + ")";
			case SMAA(quality):
				"AntialiasMode.SMAA(" + SMAAQualityTools.toCodeLiteral(quality) + ")";
			case MSAA(samples):
				"AntialiasMode.MSAA(" + samples + ")";
		};
	}

	/** Coerces loose config data into a concrete antialias mode. */
	public static function coerceDynamic(value:Dynamic, ?fallback:AntialiasMode):AntialiasMode
	{
		var resolvedFallback = sanitize(fallback);
		if (value == null) return resolvedFallback;

		if (Std.isOfType(value, String))
		{
			var text = StringTools.trim(cast value).toLowerCase();
			if (text.length == 0 || text == "off") return AntialiasMode.OFF;
			if (text == "fxaa") return AntialiasMode.FXAA(FXAAQualityTools.DEFAULT);
			if (text == "smaa") return AntialiasMode.SMAA(SMAAQualityTools.DEFAULT);
			if (text == "msaa") return AntialiasMode.MSAA(4);
			if (StringTools.startsWith(text, "fxaa:"))
			{
				return AntialiasMode.FXAA(FXAAQualityTools.coerceDynamic(text.substr(5), FXAAQualityTools.DEFAULT));
			}
			if (StringTools.startsWith(text, "smaa:"))
			{
				return AntialiasMode.SMAA(SMAAQualityTools.coerceDynamic(text.substr(5), SMAAQualityTools.DEFAULT));
			}
			if (StringTools.startsWith(text, "msaa:"))
			{
				return sanitizeMsaaSamples(Std.parseInt(text.substr(5)));
			}
			return resolvedFallback;
		}

		var typeName = Reflect.field(value, "type");
		if (Std.isOfType(typeName, String))
		{
			var typeText = StringTools.trim(cast typeName).toLowerCase();
			return switch (typeText)
			{
				case "off":
					AntialiasMode.OFF;
				case "fxaa":
					AntialiasMode.FXAA(FXAAQualityTools.coerceDynamic(Reflect.field(value, "quality"), FXAAQualityTools.DEFAULT));
				case "smaa":
					AntialiasMode.SMAA(SMAAQualityTools.coerceDynamic(Reflect.field(value, "quality"), SMAAQualityTools.DEFAULT));
				case "msaa":
					sanitizeMsaaSamples(Std.int(Reflect.field(value, "samples")));
				default:
					resolvedFallback;
			};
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

	private static function sanitizeMsaaSamples(value:Int):AntialiasMode
	{
		if (value <= 1) return AntialiasMode.OFF;
		if (value <= 2) return AntialiasMode.MSAA(2);
		if (value <= 4) return AntialiasMode.MSAA(4);
		if (value <= 8) return AntialiasMode.MSAA(8);
		return AntialiasMode.MSAA(16);
	}
}
