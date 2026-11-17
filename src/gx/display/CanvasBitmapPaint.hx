package gx.display;

import gx.math.Matrix;

/** An image mapped from pixel coordinates to canvas coordinates. */
class CanvasBitmapPaint
{
	public final bitmap:BitmapData;
	public final transform:Matrix;
	public final alpha:Float;
	public final repeat:Bool;

	public function new(bitmap:BitmapData, transform:Matrix, alpha:Float, repeat:Bool = false)
	{
		this.bitmap = bitmap;
		this.transform = transform == null ? new Matrix() : transform.clone();
		this.alpha = alpha;
		this.repeat = repeat;
	}
}
