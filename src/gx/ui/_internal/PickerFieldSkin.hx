package gx.ui._internal;

import gx.display.Canvas;
import gx.ui.IControlSkin;

@:dox(hide)
class PickerFieldSkin extends Canvas implements IControlSkin
{
	private var arrowAlphaValue:Float;
	private var arrowColorValue:Int;
	private var borderAlphaValue:Float;
	private var borderColorValue:Int;
	private var borderThicknessValue:Float;
	private var dividerAlphaValue:Float;
	private var dividerColorValue:Int;
	private var fillAlphaValue:Float;
	private var fillColorValue:Int;
	private var gutterAlphaValue:Float;
	private var gutterColorValue:Int;
	private var gutterWidthValue:Float;
	private var heightValue:Float;
	private var widthValue:Float;

	public function new(width:Float, height:Float, fillColor:Int, fillAlpha:Float, borderColor:Int, borderAlpha:Float, gutterColor:Int, gutterAlpha:Float,
		dividerColor:Int, dividerAlpha:Float, gutterWidth:Float = 22.0, borderThickness:Float = 1.0, arrowColor:Int = 0xF2FBFF, arrowAlpha:Float = 1.0)
	{
		super();
		widthValue = width;
		heightValue = height;
		fillColorValue = fillColor;
		fillAlphaValue = fillAlpha;
		borderColorValue = borderColor;
		borderAlphaValue = borderAlpha;
		gutterColorValue = gutterColor;
		gutterAlphaValue = gutterAlpha;
		dividerColorValue = dividerColor;
		dividerAlphaValue = dividerAlpha;
		gutterWidthValue = gutterWidth;
		borderThicknessValue = borderThickness;
		arrowColorValue = arrowColor;
		arrowAlphaValue = arrowAlpha;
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
		var innerLeft = inset;
		var innerTop = inset;
		var innerRight = Math.max(innerLeft, widthValue - inset);
		var innerBottom = Math.max(innerTop, heightValue - inset);
		var drawWidth = Math.max(0.0, innerRight - innerLeft);
		var drawHeight = Math.max(0.0, innerBottom - innerTop);

		graphics.clear();
		if (hasBorder)
		{
			graphics.lineStyle(borderThicknessValue, borderColorValue, borderAlphaValue);
		}
		graphics.beginFill(fillColorValue, fillAlphaValue);
		graphics.drawRect(innerLeft, innerTop, drawWidth, drawHeight);
		graphics.endFill();

		var gutterWidth = Math.min(drawWidth, Math.max(0.0, gutterWidthValue));
		if (gutterWidth > 0.0 && gutterAlphaValue > 0.0)
		{
			var gutterLeft = innerRight - gutterWidth;
			graphics.clearStroke();
			graphics.beginFill(gutterColorValue, gutterAlphaValue);
			graphics.drawRect(gutterLeft, innerTop, gutterWidth, drawHeight);
			graphics.endFill();
			if (dividerAlphaValue > 0.0)
			{
				graphics.lineStyle(1.0, dividerColorValue, dividerAlphaValue);
				var dividerX = gutterLeft + 0.5;
				graphics.moveTo(dividerX, innerTop);
				graphics.lineTo(dividerX, innerBottom);
			}

			if (arrowAlphaValue > 0.0)
			{
				var arrowWidth = Math.max(0.0, Math.min(12.0, gutterWidth - 10.0));
				var arrowHeight = Math.max(0.0, Math.min(7.0, drawHeight - 10.0));
				var centerX = gutterLeft + gutterWidth * 0.5;
				var centerY = heightValue * 0.5 + 1.0;
				if (arrowWidth > 0.0 && arrowHeight > 0.0)
				{
					graphics.beginFill(arrowColorValue, arrowAlphaValue);
					graphics.moveTo(centerX - arrowWidth * 0.5, centerY - arrowHeight * 0.5);
					graphics.lineTo(centerX + arrowWidth * 0.5, centerY - arrowHeight * 0.5);
					graphics.lineTo(centerX, centerY + arrowHeight * 0.5);
					graphics.lineTo(centerX - arrowWidth * 0.5, centerY - arrowHeight * 0.5);
					graphics.endFill();
				}
			}
		}

		sync();
	}
}
