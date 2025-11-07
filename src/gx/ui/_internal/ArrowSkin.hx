package gx.ui._internal;

import gx.display.Canvas;

@:dox(hide)
class ArrowSkin extends Canvas
{
	public function new(color:Int = 0xF2FBFF, width:Float = 10.0, height:Float = 6.0)
	{
		super();
		interactive = false;
		graphics.beginFill(color, 1.0);
		graphics.moveTo(0.0, 0.0);
		graphics.lineTo(width, 0.0);
		graphics.lineTo(width * 0.5, height);
		graphics.lineTo(0.0, 0.0);
		graphics.endFill();
		sync();
	}
}
