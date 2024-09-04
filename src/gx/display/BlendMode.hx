package gx.display;

/**
 * Blend and compositing modes supported by Graphaxe display objects.
 *
 * Some modes use fixed-function blending, while others require backdrop reads and are treated as
 * advanced compositing modes.
 */
enum abstract BlendMode(String) from String to String
{
	/** Disables color writes for the draw. */
	var NONE = "none";

	/** Standard alpha compositing. */
	var NORMAL = "normal";

	/** Additive blending. */
	var ADD = "add";

	/** Multiplicative blending. */
	var MULTIPLY = "multiply";

	/** Screen blending. */
	var SCREEN = "screen";

	/** Erases destination alpha using the source. */
	var ERASE = "erase";

	/** Uses the source as a mask. */
	var MASK = "mask";

	/** Draws the source beneath existing content. */
	var BELOW = "below";

	/** Subtractive blending. */
	var SUBTRACT = "subtract";

	/** Keeps the lighter contribution per channel. */
	var LIGHTEN = "lighten";

	/** Keeps the darker contribution per channel. */
	var DARKEN = "darken";

	/** Photoshop-style overlay compositing. */
	var OVERLAY = "overlay";

	/** Photoshop-style hard-light compositing. */
	var HARDLIGHT = "hardlight";

	/** Difference compositing. */
	var DIFFERENCE = "difference";

	/** Inverts the backdrop using the source. */
	var INVERT = "invert";

	/** Exclusion compositing. */
	var EXCLUSION = "exclusion";

	/** Soft-light compositing. */
	var SOFTLIGHT = "softlight";

	/** Color-dodge compositing. */
	var COLOR_DODGE = "colorDodge";

	/** Color-burn compositing. */
	var COLOR_BURN = "colorBurn";

	/**
	 * Checks whether a blend mode value is part of the supported Graphaxe set.
	 *
	 * @param value Blend mode to validate.
	 * @return `true` when the mode is supported.
	 */
	public static inline function isValid(value:BlendMode):Bool
	{
		return value == NONE
			|| value == NORMAL
			|| value == ADD
			|| value == MULTIPLY
			|| value == SCREEN
			|| value == ERASE
			|| value == MASK
			|| value == BELOW
			|| value == SUBTRACT
			|| value == LIGHTEN
			|| value == DARKEN
			|| value == OVERLAY
			|| value == HARDLIGHT
			|| value == DIFFERENCE
			|| value == INVERT
			|| value == EXCLUSION
			|| value == SOFTLIGHT
			|| value == COLOR_DODGE
			|| value == COLOR_BURN;
	}

	/**
	 * Checks whether a blend mode requires backdrop sampling or extra compositing passes.
	 *
	 * @param value Blend mode to inspect.
	 * @return `true` when the mode requires backdrop access.
	 */
	public static inline function requiresBackdrop(value:BlendMode):Bool
	{
		return value == OVERLAY
			|| value == HARDLIGHT
			|| value == DIFFERENCE
			|| value == INVERT
			|| value == EXCLUSION
			|| value == SOFTLIGHT
			|| value == COLOR_DODGE
			|| value == COLOR_BURN;
	}

	/**
	 * Checks whether a blend mode uses Graphaxe's advanced compositing path.
	 *
	 * @param value Blend mode to inspect.
	 * @return `true` when the mode is an advanced compositing mode.
	 */
	public static inline function isAdvanced(value:BlendMode):Bool
	{
		return requiresBackdrop(value);
	}

	/**
	 * Checks whether a blend mode can be expressed as fixed-function GPU blending.
	 *
	 * @param value Blend mode to inspect.
	 * @return `true` when the mode stays on the fixed-function path.
	 */
	public static inline function isFixedFunction(value:BlendMode):Bool
	{
		return isValid(value) && !requiresBackdrop(value);
	}

	/**
	 * Resolves the fallback renderer blend mode for a draw.
	 *
	 * Advanced modes normalize to `NORMAL` here because their visual effect is implemented through
	 * separate compositing work.
	 *
	 * @param value Requested blend mode.
	 * @return Renderer-facing fixed-function blend mode.
	 */
	public static inline function toRenderMode(value:BlendMode):BlendMode
	{
		if (value == null) return NORMAL;
		return requiresBackdrop(value) ? NORMAL : value;
	}
}
