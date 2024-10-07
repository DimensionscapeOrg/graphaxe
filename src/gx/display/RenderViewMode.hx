package gx.display;

/**
 * Render path selection for {@link RenderView}.
 */
enum abstract RenderViewMode(String) from String to String
{
	/** Preserve the legacy offscreen-texture behavior. */
	public static inline final OFFSCREEN:RenderViewMode = "offscreen";
	/** Prefer direct drawing into the current render target when the state is simple enough. */
	public static inline final DIRECT:RenderViewMode = "direct";
	/** Prefer `DIRECT` when available, otherwise fall back to `OFFSCREEN`. */
	public static inline final AUTO:RenderViewMode = "auto";

	public static function isValid(value:RenderViewMode):Bool
	{
		return value == OFFSCREEN || value == DIRECT || value == AUTO;
	}
}

