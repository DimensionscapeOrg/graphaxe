package gx.ui._internal;

import gx.display.Canvas;
import gx.ui.IControlSkin;

@:dox(hide)
class PickerItemSkin extends Canvas implements IControlSkin
{
	private var accentAlphaValue:Float;
	private var accentColorValue:Int;
	private var accentWidthValue:Float;
	private var borderAlphaValue:Float;
	private var borderColorValue:Int;
	private var borderThicknessValue:Float;
	private var fillAlphaValue:Float;
	private var fillColorValue:Int;
	private var heightValue:Float;
	private var widthValue:Float;

	public function new(width:Float, height:Float, fillColor:Int, fillAlpha:Float, borderColor:Int, borderAlpha:Float, accentColor:Int = 0x000000,
		accentAlpha:Float = 0.0, accentWidth:Float = 3.0, borderThickness:Float = 1.0)
	{
		super();
		widthValue = width;
		heightValue = height;
		fillColorValue = fillColor;
		fillAlphaValue = fillAlpha;
		borderColorValue = borderColor;
		borderAlphaValue = borderAlpha;
		accentColorValue = accentColor;
		accentAlphaValue = accentAlpha;
		accentWidthValue = accentWidth;
		borderThicknessValue = borderThickness;
		interactive = false;
		redraw();
	}

	public function setSize(width:Float, height:Float):Void
	{
		if (widthValue == width && heightValue == height) return;
		widthValue = width;
		heightValue = height;
		redraw();
	}

	private function redraw():Void
	{
		var hasBorder = borderThicknessValue > 0.0 && borderAlphaValue > 0.0;
		var inset = hasBorder ? borderThicknessValue * 0.5 : 0.0;
		var drawWidth = Math.max(0.0, widthValue - inset * 2.0);
		var drawHeight = Math.max(0.0, heightValue - inset * 2.0);

		graphics.clear();
		if (hasBorder)
		{
			graphics.lineStyle(borderThicknessValue, borderColorValue, borderAlphaValue);
		}
		graphics.beginFill(fillColorValue, fillAlphaValue);
		graphics.drawRect(inset, inset, drawWidth, drawHeight);
		graphics.endFill();

		if (accentAlphaValue > 0.0 && accentWidthValue > 0.0)
		{
			graphics.clearStroke();
			graphics.beginFill(accentColorValue, accentAlphaValue);
			graphics.drawRect(inset, inset, Math.min(drawWidth, accentWidthValue), drawHeight);
			graphics.endFill();
		}

		sync();
	}
}
