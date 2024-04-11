package gx.rendering;

import gx.display.BlendMode;
import gx.math.Matrix;

/**
 * Mutable draw-state snapshot used while traversing the display tree.
 */
class RenderState
{
	/** Accumulated alpha multiplier. */
	public var alpha:Float = 1.0;
	/** Current blend mode. */
	public var blendMode:BlendMode = BlendMode.NORMAL;
	/** Current model-view transform. */
	public var modelviewMatrix(default, null):Matrix;

	/** Creates a default render-state snapshot. */
	public function new()
	{
		modelviewMatrix = new Matrix();
	}

	/**
	 * Copies another render-state snapshot.
	 *
	 * @param other Source render state.
	 */
	public function copyFrom(other:RenderState):Void
	{
		alpha = other.alpha;
		blendMode = other.blendMode;
		modelviewMatrix.copyFrom(other.modelviewMatrix);
	}
}
