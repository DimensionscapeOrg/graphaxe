package gx.textures;

import gx.math.Rectangle;

/**
 * Lightweight shared view into a region of an existing texture.
 */
class SubTexture extends Texture
{
	/**
	 * Creates a shared subtexture.
	 *
	 * @param parentData Shared texture data owned by another texture.
	 * @param region Visible region inside the parent texture.
	 * @param frame Optional untrimmed frame rectangle.
	 * @param rotated Whether the region should use rotated atlas coordinates.
	 */
	public function new(parentData:TextureData, region:Rectangle, ?frame:Rectangle, rotated:Bool = false)
	{
		super(parentData, region, frame, false, rotated);
	}
}
