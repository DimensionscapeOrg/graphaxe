package gx.display._internal;

import gx.display.Canvas;
import gx.math.Rectangle;

@:dox(hide)
interface CanvasRenderer
{
	function render(canvas:Canvas, commands:Array<CanvasCommand>, bounds:Rectangle, pixelScale:Float, previous:CanvasSurface):CanvasSurface;
	function dispose():Void;
}
