package gx.textures;

/** Replaceable native CPU executor, not an asset scheduler. submit never runs work inline or waits
 * for it. true transfers an exactly-once job; false transfers nothing (temporarily full).
 * An accepted job must finish even after shutdown. Jobs handle their own errors and never call GL
 * or application callbacks. Implementations may adapt an existing application worker pool.
 */
interface ITextureWorkExecutor {
	var accepting(get, never):Bool;
	function submit(work:Void->Void):Bool;
}
