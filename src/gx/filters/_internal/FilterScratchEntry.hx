package gx.filters._internal;

import gx.textures.RenderTexture;

@:dox(hide)
class FilterScratchEntry
{
	public var height:Int;
	public var inUse:Bool;
	public var lastUsedTick:Int;
	public var texture:RenderTexture;
	public var width:Int;

	public function new(texture:RenderTexture, width:Int, height:Int, lastUsedTick:Int)
	{
		this.texture = texture;
		this.width = width;
		this.height = height;
		this.lastUsedTick = lastUsedTick;
		inUse = false;
	}
}
