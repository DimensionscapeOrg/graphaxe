package gx.rendering;

/**
 * Backend-neutral GPU resource description. Concrete backends own the actual
 * allocation and upload behavior.
 */
@:dox(hide)
class GPUResourceDescriptor
{
	public var hasMipMaps(default, null):Bool;
	public var height(default, null):Int;
	public var isRenderTarget(default, null):Bool;
	public var key(default, null):String;
	public var layerCount(default, null):Int;
	public var width(default, null):Int;

	public function new(key:String, width:Int, height:Int, isRenderTarget:Bool = false, hasMipMaps:Bool = false, layerCount:Int = 1)
	{
		this.key = key;
		this.width = width;
		this.height = height;
		this.isRenderTarget = isRenderTarget;
		this.hasMipMaps = hasMipMaps;
		this.layerCount = layerCount;
	}
}
