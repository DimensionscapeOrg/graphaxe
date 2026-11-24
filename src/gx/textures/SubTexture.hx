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
	 * @param flipX Whether the region is drawn mirrored left to right.
	 * @param flipY Whether the region is drawn mirrored top to bottom.
	 */
	public function new(parentData:TextureData, region:Rectangle, ?frame:Rectangle, rotated:Bool = false, flipX:Bool = false, flipY:Bool = false)
	{
		super(parentData, region, frame, false, rotated, flipX, flipY);
	}
}
