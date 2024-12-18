package gx.particles._internal;

import gx.textures.Texture;

@:dox(hide)
class ParticleVariantLayout
{
	public var arrayLayer:Int = -1;
	public var du:Float = 1.0;
	public var dv:Float = 1.0;
	public var localHeight:Float = 0.0;
	public var localWidth:Float = 0.0;
	public var localX:Float = 0.0;
	public var localY:Float = 0.0;
	public var texture:Texture;
	public var u:Float = 0.0;
	public var v:Float = 0.0;

	public function new(?texture:Texture)
	{
		if (texture != null) configure(texture);
	}

	public function configure(texture:Texture):Void
	{
		this.texture = texture;
		if (texture == null)
		{
			arrayLayer = -1;
			du = 1.0;
			dv = 1.0;
			localHeight = 0.0;
			localWidth = 0.0;
			localX = 0.0;
			localY = 0.0;
			u = 0.0;
			v = 0.0;
			return;
		}

		localX = -texture.frameX - texture.frameWidth * 0.5;
		localY = -texture.frameY - texture.frameHeight * 0.5;
		localWidth = texture.region.width;
		localHeight = texture.region.height;
		u = texture.u1;
		v = texture.v1;
		du = texture.u2 - texture.u1;
		dv = texture.v2 - texture.v1;
		arrayLayer = texture.data != null ? texture.data.arrayFamilyLayer : -1;
	}
}
