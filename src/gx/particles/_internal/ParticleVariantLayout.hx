package gx.particles._internal;

import gx.textures.Texture;

@:dox(hide)
class ParticleVariantLayout
{
	public var arrayLayer:Int = -1;
	public var du:Float = 1.0;
	public var dv:Float = 1.0;
	/** The quad as it looks, about the particle's middle. */
	public var localHeight:Float = 0.0;
	public var localWidth:Float = 0.0;
	public var localX:Float = 0.0;
	public var localY:Float = 0.0;
	/**
	 * Whether a packer turned the region on its side. Instances can't turn their UVs, so an instance of one turns its
	 * quad instead: its basis is swapped (the first column runs down the quad) and its rectangle is `rect`.
	 */
	public var rotated:Bool = false;
	/** The quad an instance draws: `local`, or on its side when `rotated`. */
	public var rectHeight:Float = 0.0;
	public var rectWidth:Float = 0.0;
	public var rectX:Float = 0.0;
	public var rectY:Float = 0.0;
	/** Which of the batch's texture sources this is on: variants cut from one atlas page share one. */
	public var source:Int = 0;
	public var texture:Texture;
	public var u:Float = 0.0;
	public var v:Float = 0.0;

	public function new(texture:Texture, source:Int = 0)
	{
		this.texture = texture;
		this.source = source;
		localX = -texture.frameX - texture.frameWidth * 0.5;
		localY = -texture.frameY - texture.frameHeight * 0.5;
		localWidth = texture.trimmedWidth;
		localHeight = texture.trimmedHeight;
		u = texture.u1;
		v = texture.v1;
		du = texture.u2 - u;
		dv = texture.v2 - v;
		arrayLayer = texture.data != null ? texture.data.arrayFamilyLayer : -1;
		rotated = texture.rotated;
		if (rotated)
		{
			rectX = localY + localHeight;
			rectY = localX;
			rectWidth = -localHeight;
			rectHeight = localWidth;
		}
		else
		{
			rectX = localX;
			rectY = localY;
			rectWidth = localWidth;
			rectHeight = localHeight;
		}
	}
}
