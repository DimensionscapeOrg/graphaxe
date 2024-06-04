package gx._internal.lime.rendering;

class ClipState
{
	public var enabled(default, null):Bool;
	public var height(default, null):Int;
	public var width(default, null):Int;
	public var x(default, null):Int;
	public var y(default, null):Int;

	public function new(enabled:Bool, x:Int, y:Int, width:Int, height:Int)
	{
		this.enabled = enabled;
		this.x = x;
		this.y = y;
		this.width = width;
		this.height = height;
	}
}
