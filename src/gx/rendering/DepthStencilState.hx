package gx.rendering;

/**
 * Lightweight depth and stencil test state.
 */
class DepthStencilState
{
	/** Whether depth testing is enabled. */
	public var depthTest:Bool;
	/** Whether stencil testing is enabled. */
	public var stencilTest:Bool;

	/**
	 * Creates depth-stencil state.
	 *
	 * @param depthTest Whether depth testing is enabled.
	 * @param stencilTest Whether stencil testing is enabled.
	 */
	public function new(depthTest:Bool = false, stencilTest:Bool = false)
	{
		this.depthTest = depthTest;
		this.stencilTest = stencilTest;
	}
}
