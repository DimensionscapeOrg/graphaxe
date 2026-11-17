package gx.display._internal;

import gx.display.CanvasGradient;
import gx.display.CanvasBitmapPaint;
import gx.utils.Color;

@:dox(hide)
class CanvasCommandPlayer
{
	public static function replay(commands:Array<CanvasCommand>, sink:CanvasCommandSink):Void
	{
		if (commands == null || sink == null) return;

		var fillColor:Color = Color.WHITE;
		var fillAlpha = 1.0;
		var hasFill = false;
		var fillGradient:CanvasGradient = null;
		var bitmapPaint:CanvasBitmapPaint = null;
		var strokeColor:Color = Color.BLACK;
		var strokeAlpha = 1.0;
		var strokeThickness = 1.0;
		var hasStroke = false;
		var pathActive = false;
		var pathDirty = false;

		inline function ensurePath():Void
		{
			if (pathActive) return;
			sink.beginPath();
			pathActive = true;
		}

		inline function flushPath():Void
		{
			if (!pathActive || !pathDirty) return;
			sink.paintPath(hasFill, fillColor, fillAlpha, hasStroke, strokeThickness, strokeColor, strokeAlpha, fillGradient, bitmapPaint);
			pathActive = false;
			pathDirty = false;
		}

		for (command in commands)
		{
			switch (command)
			{
				case Clear:
					flushPath();
					pathActive = false;
					pathDirty = false;
					hasFill = false;
					fillGradient = null;
					bitmapPaint = null;
					hasStroke = false;

				case BeginFill(color, alpha):
					flushPath();
					fillColor = color;
					fillAlpha = alpha;
					fillGradient = null;
					bitmapPaint = null;
					hasFill = true;

				case BeginGradientFill(gradient):
					flushPath();
					fillGradient = gradient;
					bitmapPaint = null;
					hasFill = gradient != null;

				case BeginBitmapFill(paint):
					flushPath();
					fillGradient = null;
					bitmapPaint = paint;
					hasFill = paint != null && paint.bitmap != null && paint.alpha > 0;

				case EndFill:
					flushPath();
					hasFill = false;
					fillGradient = null;
					bitmapPaint = null;

				case SetStroke(thickness, color, alpha):
					flushPath();
					strokeThickness = thickness;
					strokeColor = color;
					strokeAlpha = alpha;
					hasStroke = thickness > 0.0 && alpha > 0.0;

				case ClearStroke:
					flushPath();
					hasStroke = false;

				case MoveTo(x, y):
					ensurePath();
					sink.moveTo(x, y);

				case LineTo(x, y):
					ensurePath();
					sink.lineTo(x, y);
					pathDirty = true;

				case CurveTo(controlX, controlY, anchorX, anchorY):
					ensurePath();
					sink.curveTo(controlX, controlY, anchorX, anchorY);
					pathDirty = true;

				case CubicCurveTo(controlX1, controlY1, controlX2, controlY2, anchorX, anchorY):
					ensurePath();
					sink.cubicCurveTo(controlX1, controlY1, controlX2, controlY2, anchorX, anchorY);
					pathDirty = true;

				case ClosePath:
					if (pathActive)
					{
						sink.closePath();
						pathDirty = true;
					}

				case MarkPathHole:
					if (pathActive) sink.markPathHole();

				case DrawRect(x, y, width, height):
					ensurePath();
					sink.rect(x, y, width, height);
					pathDirty = true;

				case DrawRoundRect(x, y, width, height, ellipseWidth, ellipseHeight):
					ensurePath();
					sink.roundRect(x, y, width, height, ellipseWidth, ellipseHeight);
					pathDirty = true;

				case DrawRoundRectComplex(x, y, width, height, topLeft, topRight, bottomRight, bottomLeft):
					ensurePath();
					sink.roundRectComplex(x, y, width, height, topLeft, topRight, bottomRight, bottomLeft);
					pathDirty = true;

				case DrawCircle(x, y, radius):
					ensurePath();
					sink.circle(x, y, radius);
					pathDirty = true;

				case DrawEllipse(x, y, width, height):
					ensurePath();
					sink.ellipse(x, y, width, height);
					pathDirty = true;
			}
		}

		flushPath();
	}
}
