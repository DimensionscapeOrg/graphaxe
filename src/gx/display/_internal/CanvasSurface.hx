package gx.display._internal;

import gx.display.BitmapData;
import gx.textures.Texture;

@:dox(hide)
class CanvasSurface
{
	public var bitmapData:BitmapData;
	public var texture:Texture;

	public function new(?texture:Texture, ?bitmapData:BitmapData)
	{
		this.texture = texture;
		this.bitmapData = bitmapData;
	}

	public function dispose():Void
	{
		if (texture != null)
		{
			texture.dispose();
			texture = null;
		}

		if (bitmapData != null)
		{
			bitmapData.dispose();
			bitmapData = null;
		}
	}
}
