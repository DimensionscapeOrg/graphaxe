package gx.display._internal;

#if (js && html5)
import js.Browser;
import js.html.CanvasElement;
import js.html.CanvasRenderingContext2D;
import lime.graphics.Image;
import gx.display.BitmapData;
import gx.display.Canvas;
import gx.math.Rectangle;
import gx.textures.Texture;
import gx.display.CanvasGradient;
import gx.display.CanvasBitmapPaint;
import gx.utils.Color;

@:dox(hide)
class WebCanvasRenderer implements CanvasRenderer implements CanvasCommandSink
{
	private var canvasElement:CanvasElement;
	private var context2D:CanvasRenderingContext2D;

	public function new()
	{
		canvasElement = Browser.document.createCanvasElement();
		context2D = cast canvasElement.getContext("2d", {willReadFrequently: true});
		if (context2D == null)
		{
			context2D = cast canvasElement.getContext("2d");
		}
	}

	public function dispose():Void
	{
		if (canvasElement != null)
		{
			canvasElement.width = 0;
			canvasElement.height = 0;
		}
		context2D = null;
		canvasElement = null;
	}

	public function render(canvas:Canvas, commands:Array<CanvasCommand>, bounds:Rectangle, pixelScale:Float, previous:CanvasSurface):CanvasSurface
	{
		// Canvas has already rounded the raster bounds out to whole pixels.
		var nativeWidth = Std.int(Math.max(1.0, Math.fround(bounds.width * pixelScale)));
		var nativeHeight = Std.int(Math.max(1.0, Math.fround(bounds.height * pixelScale)));
		if (canvasElement.width != nativeWidth) canvasElement.width = nativeWidth;
		if (canvasElement.height != nativeHeight) canvasElement.height = nativeHeight;
		context2D.setTransform(1.0, 0.0, 0.0, 1.0, 0.0, 0.0);
		context2D.clearRect(0.0, 0.0, nativeWidth, nativeHeight);
		context2D.setTransform(pixelScale, 0.0, 0.0, pixelScale, -bounds.x * pixelScale, -bounds.y * pixelScale);
		CanvasCommandPlayer.replay(commands, this);

		var bitmapData = BitmapData.fromImage(Image.fromCanvas(canvasElement), false);
		var texture = Texture.fromBitmapData(bitmapData, false, false, pixelScale);
		return new CanvasSurface(texture, bitmapData);
	}

	public function beginPath():Void
	{
		context2D.beginPath();
	}

	public function moveTo(x:Float, y:Float):Void
	{
		context2D.moveTo(x, y);
	}

	public function lineTo(x:Float, y:Float):Void
	{
		context2D.lineTo(x, y);
	}

	public function curveTo(controlX:Float, controlY:Float, anchorX:Float, anchorY:Float):Void
	{
		context2D.quadraticCurveTo(controlX, controlY, anchorX, anchorY);
	}

	public function cubicCurveTo(controlX1:Float, controlY1:Float, controlX2:Float, controlY2:Float, anchorX:Float, anchorY:Float):Void
	{
		context2D.bezierCurveTo(controlX1, controlY1, controlX2, controlY2, anchorX, anchorY);
	}

	public function closePath():Void
	{
		context2D.closePath();
	}

	// The nonzero fill rule already uses the winding from CanvasGraphics.drawContour.
	public function markPathHole():Void {}

	public function rect(x:Float, y:Float, width:Float, height:Float):Void
	{
		context2D.rect(x, y, width, height);
	}

	public function roundRect(x:Float, y:Float, width:Float, height:Float, ellipseWidth:Float, ellipseHeight:Float):Void
	{
		var radiusX = Math.min(Math.abs(ellipseWidth) * 0.5, width * 0.5);
		var radiusY = Math.min(Math.abs(ellipseHeight) * 0.5, height * 0.5);
		context2D.moveTo(x + radiusX, y);
		context2D.lineTo(x + width - radiusX, y);
		context2D.quadraticCurveTo(x + width, y, x + width, y + radiusY);
		context2D.lineTo(x + width, y + height - radiusY);
		context2D.quadraticCurveTo(x + width, y + height, x + width - radiusX, y + height);
		context2D.lineTo(x + radiusX, y + height);
		context2D.quadraticCurveTo(x, y + height, x, y + height - radiusY);
		context2D.lineTo(x, y + radiusY);
		context2D.quadraticCurveTo(x, y, x + radiusX, y);
		context2D.closePath();
	}

	public function roundRectComplex(x:Float, y:Float, width:Float, height:Float, topLeft:Float, topRight:Float, bottomRight:Float, bottomLeft:Float):Void
	{
		var right = x + width;
		var bottom = y + height;
		context2D.moveTo(x + topLeft, y);
		context2D.lineTo(right - topRight, y);
		context2D.quadraticCurveTo(right, y, right, y + topRight);
		context2D.lineTo(right, bottom - bottomRight);
		context2D.quadraticCurveTo(right, bottom, right - bottomRight, bottom);
		context2D.lineTo(x + bottomLeft, bottom);
		context2D.quadraticCurveTo(x, bottom, x, bottom - bottomLeft);
		context2D.lineTo(x, y + topLeft);
		context2D.quadraticCurveTo(x, y, x + topLeft, y);
		context2D.closePath();
	}

	public function circle(x:Float, y:Float, radius:Float):Void
	{
		context2D.moveTo(x + radius, y);
		context2D.arc(x, y, radius, 0.0, Math.PI * 2.0);
	}

	public function ellipse(x:Float, y:Float, width:Float, height:Float):Void
	{
		var centerX = x + width * 0.5;
		var centerY = y + height * 0.5;
		context2D.save();
		context2D.translate(centerX, centerY);
		context2D.scale(width * 0.5, height * 0.5);
		context2D.moveTo(1.0, 0.0);
		context2D.arc(0.0, 0.0, 1.0, 0.0, Math.PI * 2.0);
		context2D.restore();
	}

	public function paintPath(hasFill:Bool, fillColor:Color, fillAlpha:Float, hasStroke:Bool, strokeThickness:Float, strokeColor:Color, strokeAlpha:Float,
			?fillGradient:CanvasGradient, ?bitmapPaint:CanvasBitmapPaint):Void
	{
		if (hasFill && bitmapPaint != null)
		{
			var bitmap = bitmapPaint.bitmap;
			if (bitmap.image != null && bitmap.width > 0 && bitmap.height > 0)
			{
				var pixels = bitmap.getPixels(bitmap.rect);
				if (pixels != null)
				{
					var source = Browser.document.createCanvasElement();
					source.width = bitmap.width;
					source.height = bitmap.height;
					var target = source.getContext2d();
					var data = target.createImageData(bitmap.width, bitmap.height);
					for (index in 0...pixels.length) data.data[index] = pixels.get(index);
					target.putImageData(data, 0, 0);
					var matrix = bitmapPaint.transform;
					context2D.save();
					if (!bitmapPaint.repeat) context2D.clip();
					context2D.globalAlpha = bitmapPaint.alpha;
					context2D.transform(matrix.a, matrix.b, matrix.c, matrix.d, matrix.tx, matrix.ty);
					if (bitmapPaint.repeat)
					{
						context2D.fillStyle = cast context2D.createPattern(source, "repeat");
						context2D.fill();
					}
					else
					{
						context2D.drawImage(source, 0, 0);
					}
					context2D.restore();
				}
			}
		}
		else if (hasFill)
		{
			var transform = fillGradient == null ? null : fillGradient.paintTransform;
			if (transform != null)
			{
				context2D.save();
				context2D.transform(transform.a, transform.b, transform.c, transform.d, transform.tx, transform.ty);
			}
			if (fillGradient != null)
			{
				context2D.fillStyle = cast toCanvasGradient(fillGradient);
			}
			else
			{
				context2D.fillStyle = colorToCss(fillColor, fillAlpha);
			}

			context2D.fill();
			if (transform != null) context2D.restore();
		}

		if (hasStroke)
		{
			context2D.lineWidth = strokeThickness;
			context2D.strokeStyle = colorToCss(strokeColor, strokeAlpha);
			context2D.stroke();
		}
	}

	private function toCanvasGradient(gradient:CanvasGradient):Dynamic
	{
		var ramp:Dynamic = gradient.isRadial ? context2D.createRadialGradient(gradient.fromX, gradient.fromY, gradient.innerRadius, gradient.fromX,
			gradient.fromY, gradient.outerRadius) : context2D.createLinearGradient(gradient.fromX, gradient.fromY, gradient.toX, gradient.toY);

		for (stop in gradient.stops()) ramp.addColorStop(stop.offset, colorToCss(stop.color, stop.alpha));
		return ramp;
	}

	private static function colorToCss(color:Color, alpha:Float):String
	{
		return 'rgba(${color.red}, ${color.green}, ${color.blue}, ${alpha})';
	}
}
#else
import gx.display.Canvas;
import gx.math.Rectangle;

class WebCanvasRenderer implements CanvasRenderer
{
	public function new() {}

	public function render(canvas:Canvas, commands:Array<CanvasCommand>, bounds:Rectangle, pixelScale:Float, previous:CanvasSurface):CanvasSurface
	{
		return null;
	}

	public function dispose():Void {}
}
#end
