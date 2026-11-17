package gx._internal.nanovg;

import gx._internal.nanovg._internal.NanoVGHandle;
import gx._internal.nanovg._internal.NanoVGNative;
import haxe.io.Bytes;
import gx.math.Matrix;

class NanoVGDrawContext
{
	private var handle:NanoVGHandle;

	public function new() {}

	public static function create(handle:NanoVGHandle):NanoVGDrawContext
	{
		var context = new NanoVGDrawContext();
		context.handle = handle;
		return context;
	}

	public function beginFrame(width:Float, height:Float, pixelRatio:Float):Void
	{
		NanoVGNative.beginFrame(handle, width, height, pixelRatio);
	}

	public function endFrame():Void
	{
		NanoVGNative.endFrame(handle);
	}

	public function beginPath():Void
	{
		NanoVGNative.beginPath(handle);
	}

	public function moveTo(x:Float, y:Float):Void
	{
		NanoVGNative.moveTo(handle, x, y);
	}

	public function lineTo(x:Float, y:Float):Void
	{
		NanoVGNative.lineTo(handle, x, y);
	}

	public function curveTo(controlX:Float, controlY:Float, anchorX:Float, anchorY:Float):Void
	{
		NanoVGNative.quadTo(handle, controlX, controlY, anchorX, anchorY);
	}

	public function cubicCurveTo(controlX1:Float, controlY1:Float, controlX2:Float, controlY2:Float, anchorX:Float, anchorY:Float):Void
	{
		NanoVGNative.bezierTo(handle, controlX1, controlY1, controlX2, controlY2, anchorX, anchorY);
	}

	public function closePath():Void
	{
		NanoVGNative.closePath(handle);
	}

	public function markPathHole():Void
	{
		NanoVGNative.pathWinding(handle, NanoVGNative.HOLE);
	}

	public function rect(x:Float, y:Float, width:Float, height:Float):Void
	{
		NanoVGNative.rect(handle, x, y, width, height);
	}

	public function roundRect(x:Float, y:Float, width:Float, height:Float, radius:Float):Void
	{
		NanoVGNative.roundedRect(handle, x, y, width, height, radius);
	}

	public function circle(x:Float, y:Float, radius:Float):Void
	{
		NanoVGNative.circle(handle, x, y, radius);
	}

	public function ellipse(x:Float, y:Float, width:Float, height:Float):Void
	{
		NanoVGNative.ellipse(handle, x + width * 0.5, y + height * 0.5, width * 0.5, height * 0.5);
	}

	public function fillRGBA(r:Int, g:Int, b:Int, a:Int):Void
	{
		NanoVGNative.fillRGBA(handle, r, g, b, a);
	}

	/** Sets the fill to a two-stop ramp along a line. */
	public function fillLinearGradient(sx:Float, sy:Float, ex:Float, ey:Float, r0:Int, g0:Int, b0:Int, a0:Int, r1:Int, g1:Int, b1:Int, a1:Int):Void
	{
		NanoVGNative.fillLinearGradient(handle, sx, sy, ex, ey, r0, g0, b0, a0, r1, g1, b1, a1);
	}

	/** Sets the fill to a two-stop ramp from an inner radius out to an outer one. */
	public function fillRadialGradient(cx:Float, cy:Float, innerRadius:Float, outerRadius:Float, r0:Int, g0:Int, b0:Int, a0:Int, r1:Int, g1:Int, b1:Int,
			a1:Int):Void
	{
		NanoVGNative.fillRadialGradient(handle, cx, cy, innerRadius, outerRadius, r0, g0, b0, a0, r1, g1, b1, a1);
	}

	/** A rounded rectangle whose corners may each carry their own radius. */
	public function roundRectVarying(x:Float, y:Float, width:Float, height:Float, topLeft:Float, topRight:Float, bottomRight:Float, bottomLeft:Float):Void
	{
		NanoVGNative.roundedRectVarying(handle, x, y, width, height, topLeft, topRight, bottomRight, bottomLeft);
	}

	public function strokeRGBA(r:Int, g:Int, b:Int, a:Int):Void
	{
		NanoVGNative.strokeRGBA(handle, r, g, b, a);
	}

	public function strokeWidth(value:Float):Void
	{
		NanoVGNative.strokeWidth(handle, value);
	}

	public function fill():Void
	{
		NanoVGNative.fill(handle);
	}

	public function createImageRGBA(width:Int, height:Int, bytes:Bytes, repeat:Bool):Int
	{
		var flags = NanoVGNative.IMAGE_PREMULTIPLIED;
		if (repeat) flags |= NanoVGNative.IMAGE_REPEATX | NanoVGNative.IMAGE_REPEATY;
		return NanoVGNative.createImageRGBA(handle, width, height, flags, bytes.getData());
	}

	public function deleteImage(image:Int):Void
	{
		NanoVGNative.deleteImage(handle, image);
	}

	public function fillImagePaint(image:Int, width:Int, height:Int, matrix:Matrix, alpha:Float):Void
	{
		NanoVGNative.fillImagePaint(handle, image, width, height, matrix.a, matrix.b, matrix.c, matrix.d, matrix.tx, matrix.ty, alpha);
	}

	public function stroke():Void
	{
		NanoVGNative.stroke(handle);
	}

	public function save():Void
	{
		NanoVGNative.save(handle);
	}

	public function restore():Void
	{
		NanoVGNative.restore(handle);
	}

	public function resetTransform():Void
	{
		NanoVGNative.resetTransform(handle);
	}

	public function transform(a:Float, b:Float, c:Float, d:Float, tx:Float, ty:Float):Void
	{
		NanoVGNative.transform(handle, a, b, c, d, tx, ty);
	}
}
