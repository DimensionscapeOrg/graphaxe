package gx.display;

import lime.utils.Float32Array;
import gx.errors.ArgumentError;
import gx.textures.Texture;

/**
 * Shared immutable frame source data for one or more {@link Animation} instances.
 */
class AnimationFrames
{
	/** Frame textures in playback order. */
	public var textures(default, null):Array<Texture>;
	/** Number of frames in the shared set. */
	public var numFrames(get, never):Int;

	@:allow(gx.display.Animation)
	private var layouts(default, null):Array<Float32Array>;

	/**
	 * Creates a shared frame set.
	 *
	 * @param textures Frame textures in playback order.
	 * @throws ArgumentError If no textures are supplied.
	 */
	public function new(textures:Array<Texture>)
	{
		var sourceTextures = textures != null ? textures.copy() : [];
		if (sourceTextures.length == 0)
		{
			throw new ArgumentError("AnimationFrames requires at least one texture.");
		}

		this.textures = sourceTextures;
		layouts = [];
		for (texture in sourceTextures)
		{
			layouts.push(Animation.createFrameLayout(texture));
		}
	}

	private function get_numFrames():Int
	{
		return textures.length;
	}
}
