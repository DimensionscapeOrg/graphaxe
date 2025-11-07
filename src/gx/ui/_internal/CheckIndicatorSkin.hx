package gx.ui._internal;

import gx.display.Canvas;
import gx.ui.IControlSkin;

@:dox(hide)
class CheckIndicatorSkin extends Canvas implements IControlSkin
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
		var strokeThickness = Math.max(1.0, size / 18.0);
		var markThickness = Math.max(1.5, size / 9.0);
		var inset = strokeThickness * 0.5;
		var drawSize = Math.max(0.0, size - strokeThickness);
		var drawRadius = Math.max(0.0, size * (10.0 / 18.0) - strokeThickness);

		graphics.clear();
		graphics.lineStyle(strokeThickness, selectedValue ? accentColorValue : borderColorValue, disabledValue ? 0.72 : 1.0);
		graphics.beginFill(surfaceColorValue, disabledValue ? 0.72 : 1.0);
		graphics.drawRoundRect(inset, inset, drawSize, drawSize, drawRadius, drawRadius);
		graphics.endFill();

		if (selectedValue)
		{
			graphics.lineStyle(markThickness, accentColorValue, disabledValue ? 0.75 : 1.0);
			graphics.moveTo(size * (4.0 / 18.0), size * (9.0 / 18.0));
			graphics.lineTo(size * (7.0 / 18.0), size * (12.5 / 18.0));
			graphics.lineTo(size * (14.0 / 18.0), size * (5.0 / 18.0));
		}

		sync();
	}
}
