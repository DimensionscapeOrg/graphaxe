package gx.rendering;

@:dox(hide)
interface RenderDevice
{
	var context(get, never):RenderContext;
	function dispose():Void;
	function invalidate():Void;
	function setProfilingEnabled(value:Bool):Void;
}
