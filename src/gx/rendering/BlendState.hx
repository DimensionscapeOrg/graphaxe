package gx.rendering;

import gx.display.BlendMode;

/**
 * Lightweight blend-state wrapper used by renderer and material code.
 */
class BlendState
{
	/** Blend mode to apply while rendering. */
	public var mode:BlendMode;

	/**
	 * Creates a blend-state wrapper.
	 *
	 * @param mode Blend mode to apply.
	 */
	public function new(mode:BlendMode)
	{
		this.mode = mode;
	}
}
