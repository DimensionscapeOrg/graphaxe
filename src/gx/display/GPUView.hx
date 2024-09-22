package gx.display;

import gx.gpu.GPUContext;

/**
 * Backwards-compatible alias for {@link RenderView}.
 */
@:deprecated("Use gx.display.RenderView instead.")
class GPUView extends RenderView
{
	public function new(viewWidth:Float = 64.0, viewHeight:Float = 64.0, ?renderCallback:GPUContext->Void)
	{
		super(viewWidth, viewHeight, renderCallback);
	}
}
