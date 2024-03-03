package gx.utils;

/**
 * Stage alignment modes used together with {@link ScaleMode}.
 */
abstract StageAlign(String) from String to String
{
	/** Align to the top-left corner. */
	public static inline final TOP_LEFT:StageAlign = "topLeft";
	/** Align to the top edge. */
	public static inline final TOP:StageAlign = "top";
	/** Align to the top-right corner. */
	public static inline final TOP_RIGHT:StageAlign = "topRight";
	/** Align to the left edge. */
	public static inline final LEFT:StageAlign = "left";
	/** Center alignment. */
	public static inline final CENTER:StageAlign = "center";
	/** Align to the right edge. */
	public static inline final RIGHT:StageAlign = "right";
	/** Align to the bottom-left corner. */
	public static inline final BOTTOM_LEFT:StageAlign = "bottomLeft";
	/** Align to the bottom edge. */
	public static inline final BOTTOM:StageAlign = "bottom";
	/** Align to the bottom-right corner. */
	public static inline final BOTTOM_RIGHT:StageAlign = "bottomRight";

	/** Returns `true` when the value is a known stage alignment. */
	public static inline function isValid(value:StageAlign):Bool
	{
		return value == TOP_LEFT
			|| value == TOP
			|| value == TOP_RIGHT
			|| value == LEFT
			|| value == CENTER
			|| value == RIGHT
			|| value == BOTTOM_LEFT
			|| value == BOTTOM
			|| value == BOTTOM_RIGHT;
	}
}
