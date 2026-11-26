package gx.text.engine;

import lime.text.harfbuzz.HBDirection;
import gx.text.AntiAliasType;

/**
 * Rendering and shaping options that influence glyph shaping, metrics, and rasterization.
 *
 * These settings are usually derived from a field plus any active semantic extensions.
 */
final class TextShapingSettings {
	private static inline var FT_LOAD_NO_HINTING:Int = 2;

	/** Default shaping settings used when no explicit settings are supplied. */
	public static var DEFAULT(default, null):TextShapingSettings = new TextShapingSettings();

	/** Requested anti-alias mode for shaping and raster decisions. */
	public var antiAliasType(default, null):AntiAliasType;
	/** Alpha-mask sharpness value used during glyph rasterization. */
	public var sharpness(default, null):Float;
	/** Alpha-mask thickness value used during glyph rasterization. */
	public var thickness(default, null):Float;
	/** Requested bidi direction mode. */
	public var directionMode(default, null):TextDirectionMode;
	/** Reuse and retain complete shaped strings. Disable for one-use animated counter values. Glyph caches are unaffected. */
	public var cacheShapes(default, null):Bool;

	/** Creates a new shaping-settings bundle. */
	public function new(?antiAliasType:AntiAliasType, sharpness:Float = 0.0, thickness:Float = 0.0,
			directionMode:TextDirectionMode = AUTO, cacheShapes:Bool = true) {
		this.antiAliasType = antiAliasType == null ? AntiAliasType.NORMAL : antiAliasType;
		this.sharpness = sharpness;
		this.thickness = thickness;
		this.directionMode = directionMode;
		this.cacheShapes = cacheShapes;
	}

	/** Returns `DEFAULT` when `settings` is `null`. */
	public static inline function resolve(settings:Null<TextShapingSettings>):TextShapingSettings {
		return settings == null ? DEFAULT : settings;
	}

	/** Returns whether two shaping-setting bundles are effectively equivalent. */
	public static inline function equals(left:Null<TextShapingSettings>, right:Null<TextShapingSettings>):Bool {
		var resolvedLeft:TextShapingSettings = resolve(left);
		var resolvedRight:TextShapingSettings = resolve(right);
		return resolvedLeft.antiAliasType == resolvedRight.antiAliasType
			&& Math.abs(resolvedLeft.sharpness - resolvedRight.sharpness) <= 0.0001
			&& Math.abs(resolvedLeft.thickness - resolvedRight.thickness) <= 0.0001
			&& resolvedLeft.directionMode == resolvedRight.directionMode
			&& resolvedLeft.cacheShapes == resolvedRight.cacheShapes;
	}

	/** Returns a compact cache key for shaping and raster caches. */
	public inline function cacheKey():String {
		return Std.string(antiAliasType).toLowerCase() + "|"
			+ Std.int(Math.round(sharpness)) + "|" + Std.int(Math.round(thickness)) + "|" + Std.string(directionMode).toLowerCase();
	}

	/** Returns `true` when glyphs are to be rasterized for where they are between pixels. */
	public inline function usesGlyphPhases():Bool {
		return antiAliasType == AntiAliasType.SUBPIXEL;
	}

	/** Returns an explicit Harfbuzz direction request when one is needed. */
	public inline function resolveRequestedHarfbuzzDirection():Null<HBDirection> {
		return switch (directionMode) {
			case LTR: HBDirection.LTR;
			case RTL: HBDirection.RTL;
			default: null;
		}
	}

	/** Returns the fallback run direction used when explicit bidi analysis is unavailable. */
	public inline function resolveFallbackRunDirection():HBDirection {
		return switch (directionMode) {
			case RTL: HBDirection.RTL;
			default: HBDirection.LTR;
		}
	}

	/** Returns Harfbuzz load flags derived from the current settings. */
	public inline function resolveHarfbuzzLoadFlags():Int {
		return FT_LOAD_NO_HINTING;
	}

	/** Returns native glyph load flags derived from the current settings. */
	public inline function resolveNativeGlyphLoadFlags():Int {
		return FT_LOAD_NO_HINTING;
	}

	/** Returns `true` when native glyph masks should be post-adjusted. */
	public inline function usesNativeGlyphMaskAdjustment():Bool {
		return Math.abs(sharpness) > 0.0001 || Math.abs(thickness) > 0.0001;
	}

	/** Resolves the thickness bias applied to native glyph mask adjustment. */
	public inline function resolveNativeGlyphThicknessBias():Float {
		return (thickness / 200.0) * 0.16;
	}

	/** Resolves the contrast multiplier applied to native glyph mask adjustment. */
	public inline function resolveNativeGlyphSharpnessContrast():Float {
		var normalizedSharpness:Float = sharpness / 400.0;
		if (normalizedSharpness >= 0.0) {
			return 1.0 + (normalizedSharpness * 0.75);
		}

		return 1.0 / (1.0 + ((-normalizedSharpness) * 0.75));
	}
}
