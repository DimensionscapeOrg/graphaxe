package gx.display._internal;

import gx.display.CanvasGradient;
import gx.display.CanvasBitmapPaint;
import gx.utils.Color;

@:dox(hide)
interface CanvasCommandSink
{
	function beginPath():Void;
	function moveTo(x:Float, y:Float):Void;
	function lineTo(x:Float, y:Float):Void;
	function curveTo(controlX:Float, controlY:Float, anchorX:Float, anchorY:Float):Void;
	function cubicCurveTo(controlX1:Float, controlY1:Float, controlX2:Float, controlY2:Float, anchorX:Float, anchorY:Float):Void;
	function closePath():Void;
	function markPathHole():Void;
	function rect(x:Float, y:Float, width:Float, height:Float):Void;
	function roundRect(x:Float, y:Float, width:Float, height:Float, ellipseWidth:Float, ellipseHeight:Float):Void;

	/**
		A rounded rectangle whose corners each carry their own radius.

		Radii, not ellipse diameters, and in CSS order: top-left,
		top-right, bottom-right, bottom-left. They arrive already clamped
		so no pair along an edge can exceed that edge.
	**/
	function roundRectComplex(x:Float, y:Float, width:Float, height:Float, topLeft:Float, topRight:Float, bottomRight:Float, bottomLeft:Float):Void;
	function circle(x:Float, y:Float, radius:Float):Void;
	function ellipse(x:Float, y:Float, width:Float, height:Float):Void;
	/**
		Paints the current path.

		`fillGradient` is null for a solid fill, in which case `fillColor`
		and `fillAlpha` describe it. When a gradient is present it
		replaces the solid colour entirely. `bitmapPaint` likewise replaces
		the solid colour when the path uses a bitmap.
	**/
	function paintPath(hasFill:Bool, fillColor:Color, fillAlpha:Float, hasStroke:Bool, strokeThickness:Float, strokeColor:Color, strokeAlpha:Float,
		?fillGradient:CanvasGradient, ?bitmapPaint:CanvasBitmapPaint):Void;
}
