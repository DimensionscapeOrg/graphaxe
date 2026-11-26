package gx.display._internal;

#if lime_cairo
import lime.graphics.cairo.Cairo;
import lime.graphics.cairo.CairoImageSurface;
import gx.display.BitmapData;
import gx.display.Canvas;
import gx.math.Rectangle;
import gx.textures.Texture;
import lime.graphics.cairo.CairoPattern;
import lime.graphics.cairo.CairoExtend;
import lime.math.Matrix3;
import gx.display.CanvasGradient;
import gx.display.CanvasBitmapPaint;
import lime.graphics.PixelFormat;
import gx.utils.Color;

@:dox(hide)
class CairoCanvasRenderer implements CanvasRenderer implements CanvasCommandSink
{
	private var cairo:Cairo;

	public function new() {}

	public function dispose():Void
	{
		cairo = null;
	}

	public function render(canvas:Canvas, commands:Array<CanvasCommand>, bounds:Rectangle, pixelScale:Float, previous:CanvasSurface):CanvasSurface
	{
		// Canvas has already rounded the raster bounds out to whole pixels.
		var nativeWidth = Std.int(Math.max(1.0, Math.fround(bounds.width * pixelScale)));
		var nativeHeight = Std.int(Math.max(1.0, Math.fround(bounds.height * pixelScale)));
		var bitmapData = BitmapData.fromBytes(nativeWidth, nativeHeight, haxe.io.Bytes.alloc(nativeWidth * nativeHeight * 4), true, true);
		var surface = CairoImageSurface.fromImage(bitmapData.image);
		cairo = new Cairo(surface);
		cairo.setOperator(CLEAR);
		cairo.paint();
		cairo.setOperator(OVER);
		cairo.identityMatrix();
		cairo.scale(pixelScale, pixelScale);
		cairo.translate(-bounds.x, -bounds.y);
		CanvasCommandPlayer.replay(commands, this);
		surface.flush();
		normalizeCairoPixelOrder(bitmapData);
		bitmapData.image.premultiplied = true;
		var texture = Texture.fromBitmapData(bitmapData, false, false, pixelScale);
		return new CanvasSurface(texture, bitmapData);
	}

	public function beginPath():Void
	{
		cairo.newPath();
	}

	public function moveTo(x:Float, y:Float):Void
	{
		cairo.moveTo(x, y);
	}

	public function lineTo(x:Float, y:Float):Void
	{
		cairo.lineTo(x, y);
	}

	public function curveTo(controlX:Float, controlY:Float, anchorX:Float, anchorY:Float):Void
	{
		if (!cairo.hasCurrentPoint)
		{
			cairo.moveTo(anchorX, anchorY);
			return;
		}

		var current = cairo.currentPoint;
		var cx1 = current.x + (2.0 / 3.0) * (controlX - current.x);
		var cy1 = current.y + (2.0 / 3.0) * (controlY - current.y);
		var cx2 = anchorX + (2.0 / 3.0) * (controlX - anchorX);
		var cy2 = anchorY + (2.0 / 3.0) * (controlY - anchorY);
		cairo.curveTo(cx1, cy1, cx2, cy2, anchorX, anchorY);
	}

	public function cubicCurveTo(controlX1:Float, controlY1:Float, controlX2:Float, controlY2:Float, anchorX:Float, anchorY:Float):Void
	{
		cairo.curveTo(controlX1, controlY1, controlX2, controlY2, anchorX, anchorY);
	}

	public function closePath():Void
	{
		cairo.closePath();
	}

	// The nonzero fill rule already uses the winding from CanvasGraphics.drawContour.
	public function markPathHole():Void {}

	public function rect(x:Float, y:Float, width:Float, height:Float):Void
	{
		cairo.rectangle(x, y, width, height);
	}

	public function roundRect(x:Float, y:Float, width:Float, height:Float, ellipseWidth:Float, ellipseHeight:Float):Void
	{
		var radiusX = Math.min(Math.abs(ellipseWidth) * 0.5, width * 0.5);
		var radiusY = Math.min(Math.abs(ellipseHeight) * 0.5, height * 0.5);
		var kappa = 0.5522847498307936;
		var ox = radiusX * kappa;
		var oy = radiusY * kappa;
		var right = x + width;
		var bottom = y + height;
		cairo.moveTo(x + radiusX, y);
		cairo.lineTo(right - radiusX, y);
		cairo.curveTo(right - radiusX + ox, y, right, y + radiusY - oy, right, y + radiusY);
		cairo.lineTo(right, bottom - radiusY);
		cairo.curveTo(right, bottom - radiusY + oy, right - radiusX + ox, bottom, right - radiusX, bottom);
		cairo.lineTo(x + radiusX, bottom);
		cairo.curveTo(x + radiusX - ox, bottom, x, bottom - radiusY + oy, x, bottom - radiusY);
		cairo.lineTo(x, y + radiusY);
		cairo.curveTo(x, y + radiusY - oy, x + radiusX - ox, y, x + radiusX, y);
		cairo.closePath();
	}

	public function roundRectComplex(x:Float, y:Float, width:Float, height:Float, topLeft:Float, topRight:Float, bottomRight:Float, bottomLeft:Float):Void
	{
		// The circle-from-beziers constant: a quarter arc of radius r is
		// approximated to within a thousandth by control points r * kappa
		// along the tangents.
		var kappa = 0.5522847498307936;
		var right = x + width;
		var bottom = y + height;

		cairo.moveTo(x + topLeft, y);
		cairo.lineTo(right - topRight, y);
		cairo.curveTo(right - topRight + topRight * kappa, y, right, y + topRight - topRight * kappa, right, y + topRight);
		cairo.lineTo(right, bottom - bottomRight);
		cairo.curveTo(right, bottom - bottomRight + bottomRight * kappa, right - bottomRight + bottomRight * kappa, bottom, right - bottomRight, bottom);
		cairo.lineTo(x + bottomLeft, bottom);
		cairo.curveTo(x + bottomLeft - bottomLeft * kappa, bottom, x, bottom - bottomLeft + bottomLeft * kappa, x, bottom - bottomLeft);
		cairo.lineTo(x, y + topLeft);
		cairo.curveTo(x, y + topLeft - topLeft * kappa, x + topLeft - topLeft * kappa, y, x + topLeft, y);
		cairo.closePath();
	}

	public function circle(x:Float, y:Float, radius:Float):Void
	{
		// Cairo joins an arc to where the path had got to, so a circle starts a contour of its own.
		cairo.moveTo(x + radius, y);
		cairo.arc(x, y, radius, 0.0, Math.PI * 2.0);
	}

	public function ellipse(x:Float, y:Float, width:Float, height:Float):Void
	{
		var centerX = x + width * 0.5;
		var centerY = y + height * 0.5;
		cairo.save();
		cairo.translate(centerX, centerY);
		cairo.scale(width * 0.5, height * 0.5);
		cairo.moveTo(1.0, 0.0);
		cairo.arc(0.0, 0.0, 1.0, 0.0, Math.PI * 2.0);
		cairo.restore();
	}

	/**
		Sets the source to a solid colour, or to a two-stop pattern when a
		gradient is present. The pattern is released straight after use:
		Cairo hands back an owned reference, and a canvas repaints often.
	**/
	private function applyFill(fillColor:Color, fillAlpha:Float, fillGradient:CanvasGradient):Void
	{
		if (fillGradient == null)
		{
			cairo.setSourceRGBA(fillColor.red / 255.0, fillColor.green / 255.0, fillColor.blue / 255.0, fillAlpha);
			return;
		}

		var pattern = fillGradient.isRadial ? CairoPattern.createRadial(fillGradient.fromX, fillGradient.fromY, fillGradient.innerRadius, fillGradient.fromX,
			fillGradient.fromY, fillGradient.outerRadius) : CairoPattern.createLinear(fillGradient.fromX, fillGradient.fromY, fillGradient.toX,
				fillGradient.toY);
		if (fillGradient.paintTransform != null)
		{
			var inverse = fillGradient.paintTransform.clone().invert();
			pattern.matrix = new Matrix3(inverse.a, inverse.b, inverse.c, inverse.d, inverse.tx, inverse.ty);
		}

		for (stop in fillGradient.stops())
		{
			pattern.addColorStopRGBA(stop.offset, stop.color.red / 255.0, stop.color.green / 255.0, stop.color.blue / 255.0, stop.alpha);
		}

		// No matching release: CairoPattern is an abstract over a
		// CFFIPointer, which lime finalizes through the GC. Assigning it
		// as the source is the whole of the ownership story.
		cairo.source = pattern;
	}

	public function paintPath(hasFill:Bool, fillColor:Color, fillAlpha:Float, hasStroke:Bool, strokeThickness:Float, strokeColor:Color, strokeAlpha:Float,
			?fillGradient:CanvasGradient, ?bitmapPaint:CanvasBitmapPaint):Void
	{
		if (hasFill && bitmapPaint != null)
		{
			var bitmap = bitmapPaint.bitmap;
			if (bitmap.image != null && bitmap.width > 0 && bitmap.height > 0)
			{
				var image = bitmap.image.clone();
				image.format = PixelFormat.BGRA32;
				image.premultiplied = true;
				var pattern = CairoPattern.createForSurface(CairoImageSurface.fromImage(image));
				if (bitmapPaint.repeat) pattern.extend = CairoExtend.REPEAT;
				var inverse = bitmapPaint.transform.clone().invert();
				pattern.matrix = new Matrix3(inverse.a, inverse.b, inverse.c, inverse.d, inverse.tx, inverse.ty);
				cairo.save();
				cairo.clipPreserve();
				cairo.source = pattern;
				cairo.paintWithAlpha(bitmapPaint.alpha);
				cairo.restore();
			}
			if (!hasStroke)
			{
				cairo.newPath();
				return;
			}
			hasFill = false;
		}
		if (hasFill && hasStroke)
		{
			applyFill(fillColor, fillAlpha, fillGradient);
			cairo.fillPreserve();
			cairo.lineWidth = strokeThickness;
			cairo.setSourceRGBA(strokeColor.red / 255.0, strokeColor.green / 255.0, strokeColor.blue / 255.0, strokeAlpha);
			cairo.stroke();
		}
		else if (hasFill)
		{
			applyFill(fillColor, fillAlpha, fillGradient);
			cairo.fill();
		}
		else if (hasStroke)
		{
			cairo.lineWidth = strokeThickness;
			cairo.setSourceRGBA(strokeColor.red / 255.0, strokeColor.green / 255.0, strokeColor.blue / 255.0, strokeAlpha);
			cairo.stroke();
		}
		else
		{
			cairo.newPath();
		}
	}

	/**
		Reorders Cairo's output into the channel order textures expect.

		Cairo's ARGB32 surface is premultiplied BGRA in little-endian
		memory; Graphaxe texture data is premultiplied RGBA. Swapping the
		blue and red bytes is the whole conversion.

		It runs on `image.buffer.data` -- the raw memory -- and not on
		`getPixels`/`setPixels`, which is the trap this once fell into.
		Those two speak Lime's canonical ARGB order and un-premultiply on
		the way out, so a swap of bytes 0 and 2 exchanged *alpha* with
		green rather than blue with red. Every translucent fill came back
		near-opaque and biased bright, which looked like a gradient fault
		and was not one: a plain `beginFill` at a quarter alpha was just
		as wrong.
	**/
	private static function normalizeCairoPixelOrder(bitmapData:BitmapData):Void
	{
		var data = bitmapData.image.buffer.data;
		if (data == null) return;
		var index = 0;
		var length = data.length;
		while (index + 3 < length)
		{
			var blue = data[index];
			data[index] = data[index + 2];
			data[index + 2] = blue;
			index += 4;
		}
		bitmapData.image.dirty = true;
		bitmapData.image.version++;
	}
}
#else
import gx.display.Canvas;
import gx.math.Rectangle;

class CairoCanvasRenderer implements CanvasRenderer
{
	public function new() {}

	public function render(canvas:Canvas, commands:Array<CanvasCommand>, bounds:Rectangle, pixelScale:Float, previous:CanvasSurface):CanvasSurface
	{
		return null;
	}

	public function dispose():Void {}
}
#end
