package gx.rendering;

/** Optional loss-time abandonment. Called before restoration, with no usable GPU context. */
interface IContextLossContext {
	/** Forget storage already destroyed by the host, without issuing GPU commands.
	 * Return false when this backend still requires restore-time invalidation.
	 */
	function abandonContext():Bool;
}
