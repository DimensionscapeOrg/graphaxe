package gx.display._internal;

import gx.display.CanvasGradient;
import gx.display.CanvasBitmapPaint;
import gx.utils.Color;

@:dox(hide)
enum CanvasCommand
{
	Clear;
	BeginFill(color:Color, alpha:Float);
	BeginGradientFill(gradient:CanvasGradient);
	BeginBitmapFill(paint:CanvasBitmapPaint);
	EndFill;
	SetStroke(thickness:Float, color:Color, alpha:Float);
	ClearStroke;
	MoveTo(x:Float, y:Float);
	LineTo(x:Float, y:Float);
	CurveTo(controlX:Float, controlY:Float, anchorX:Float, anchorY:Float);
	CubicCurveTo(controlX1:Float, controlY1:Float, controlX2:Float, controlY2:Float, anchorX:Float, anchorY:Float);
	ClosePath;
	MarkPathHole;
	DrawRect(x:Float, y:Float, width:Float, height:Float);
	DrawRoundRect(x:Float, y:Float, width:Float, height:Float, ellipseWidth:Float, ellipseHeight:Float);
	DrawRoundRectComplex(x:Float, y:Float, width:Float, height:Float, topLeft:Float, topRight:Float, bottomRight:Float, bottomLeft:Float);
	DrawCircle(x:Float, y:Float, radius:Float);
	DrawEllipse(x:Float, y:Float, width:Float, height:Float);
}
