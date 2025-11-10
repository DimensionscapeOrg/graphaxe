package gx.ui._internal;

import gx.display.Canvas;
import gx.ui.IControlSkin;

@:dox(hide)
class RadioIndicatorSkin extends Canvas implements IControlSkin
{
	private var accentColorValue:Int;
	private var borderColorValue:Int;
	private var disabledValue:Bool;
	private var selectedValue:Bool;
	private var sizeValue:Float = 18.0;
	private var surfaceColorValue:Int;

	public function new(selected:Bool, disabled:Bool, accentColor:Int, surfaceColor:Int = 0xFFFFFF, borderColor:Int = 0xDADCE0)
	{
		super();
		interactive = false;
		selectedValue = selected;
		disabledValue = disabled;
		accentColorValue = accentColor;
		surfaceColorValue = surfaceColor;
		borderColorValue = borderColor;
		redraw();
	}

	public function setSize(width:Float, height:Float):Void
	{
		var size = Math.min(width, height);
		if (sizeValue == size) return;
		sizeValue = size;
		redraw();
	}

	private function redraw():Void
	{
		var size = sizeValue > 0.0 ? sizeValue : 18.0;
		var center = size * 0.5;
		var borderThickness = Math.max(1.0, size * (1.5 / 18.0));
		var outerRadius = Math.max(0.0, size * 0.5 - borderThickness * 0.5);
		var innerRadius = size * (3.6 / 18.0);

		graphics.clear();
		graphics.lineStyle(borderThickness, selectedValue ? accentColorValue : borderColorValue, disabledValue ? 0.72 : 1.0);
		graphics.beginFill(surfaceColorValue, disabledValue ? 0.72 : 1.0);
		graphics.drawCircle(center, center, outerRadius);
		graphics.endFill();

		if (selectedValue)
		{
			graphics.clearStroke();
			graphics.beginFill(accentColorValue, disabledValue ? 0.75 : 1.0);
			graphics.drawCircle(center, center, innerRadius);
			graphics.endFill();
		}

		sync();
	}
}
