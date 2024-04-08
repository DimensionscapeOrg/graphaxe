package gx.rendering;

import gx.textures.Texture;

/** Optional loader/backend-neutral observation. Observation must not mutate resources;
 * maintenance must defer while an enclosing rendering scope is active. */
interface ITextureUsageObserver {
	function beforeRender(context:RenderContext):Void;
	function observeTexture(texture:Texture):Void;
	/** A main-stage retained replay uses the preceding submission's resources without rebuilding them. */
	function replayRetainedFrame():Void;
}
