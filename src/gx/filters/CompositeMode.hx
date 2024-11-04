package gx.filters;

/**
 * Composition modes used by {@link CompositeFilter}.
 */
class CompositeMode
{
	/** Standard source-over blending. */
	public static inline var NORMAL:String = "normal";
	/** Composite only where the base alpha already exists. */
	public static inline var INSIDE:String = "inside";
	/** Inside composite that replaces the base result. */
	public static inline var INSIDE_KNOCKOUT:String = "insideKnockout";
	/** Composite only outside the existing base alpha. */
	public static inline var OUTSIDE:String = "outside";
	/** Outside composite that replaces the base result. */
	public static inline var OUTSIDE_KNOCKOUT:String = "outsideKnockout";

	/** Returns `true` when the mode string is one of the built-in composite modes. */
	public static function isValid(value:String):Bool
	{
		return value == NORMAL
			|| value == INSIDE
			|| value == INSIDE_KNOCKOUT
			|| value == OUTSIDE
			|| value == OUTSIDE_KNOCKOUT;
	}
}
