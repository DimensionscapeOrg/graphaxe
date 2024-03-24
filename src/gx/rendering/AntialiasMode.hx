package gx.rendering;

/**
 * Graphaxe-owned antialiasing modes applied as an optional final presentation pass.
 */
enum AntialiasMode
{
	/** Disable Graphaxe-owned antialiasing. */
	OFF;
	/** Enable a single-pass FXAA-style post filter with a named quality preset. */
	FXAA(quality:FXAAQuality);
	/** Enable a multi-pass SMAA-style post filter with a named quality preset. */
	SMAA(quality:SMAAQuality);
	/** Render the scene into a multisampled target, then resolve it for presentation. */
	MSAA(samples:Int);
}
