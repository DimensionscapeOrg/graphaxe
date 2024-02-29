package gx.utils;

import gx.display.BitmapData;
import gx.math.Rectangle;

/**
 * Bitmap-focused gradient helpers.
 *
 * This first pass stays deliberately small and focuses on linear gradients
 * that can be sampled as colors or written directly into `BitmapData`.
 */
class GradientUtil
{
	/**
	 * Creates a sampled linear gradient color array.
	 */
	public static function createLinearArray(length:Int, colors:Array<Color>):Array<Color>
	{
		var result:Array<Color> = [];
		if (length <= 0) return result;

		if (length == 1)
		{
			result.push(sampleLinear(colors, 0.0));
			return result;
		}

		for (index in 0...length)
		{
			result.push(sampleLinear(colors, index / (length - 1)));
		}

		return result;
	}

	/**
	 * Creates a bitmap filled with a linear gradient.
	 */
	public static function createLinearBitmapData(width:Int, height:Int, colors:Array<Color>, angleDegrees:Float = 90.0, chunkSize:Int = 1,
			transparent:Bool = true):BitmapData
	{
		var bitmapData = new BitmapData(width, height, transparent, 0x00000000);
		return fillLinear(bitmapData, colors, angleDegrees, null, chunkSize);
	}

	/**
	 * Writes a linear gradient into an existing bitmap.
	 */
	public static function fillLinear(bitmapData:BitmapData, colors:Array<Color>, angleDegrees:Float = 90.0, ?targetRect:Rectangle, chunkSize:Int = 1):BitmapData
	{
		if (bitmapData == null) return null;

		var rect = targetRect != null ? targetRect.clone() : bitmapData.rect.clone();
		if (rect.width <= 0.0 || rect.height <= 0.0) return bitmapData;

		var radians = angleDegrees * (Math.PI / 180.0);
		var directionX = Math.cos(radians);
		var directionY = Math.sin(radians);
		var localWidth = rect.width;
		var localHeight = rect.height;
		var maxX = localWidth - 1.0;
		var maxY = localHeight - 1.0;

		var minProjection = Math.POSITIVE_INFINITY;
		var maxProjection = Math.NEGATIVE_INFINITY;
		for (corner in [
			project(0.0, 0.0, directionX, directionY),
			project(maxX, 0.0, directionX, directionY),
			project(0.0, maxY, directionX, directionY),
			project(maxX, maxY, directionX, directionY)
		])
		{
			if (corner < minProjection) minProjection = corner;
			if (corner > maxProjection) maxProjection = corner;
		}

		var projectionRange = maxProjection - minProjection;
		var startX = Std.int(Math.floor(rect.x));
		var endX = Std.int(Math.ceil(rect.x + rect.width));
		var startY = Std.int(Math.floor(rect.y));
		var endY = Std.int(Math.ceil(rect.y + rect.height));

		for (y in startY...endY)
		{
			for (x in startX...endX)
			{
				var localX = x - rect.x;
				var localY = y - rect.y;
				var projection = project(localX + 0.5, localY + 0.5, directionX, directionY);
				if (chunkSize > 1 && projectionRange > 0.0)
				{
					projection = minProjection + Math.floor((projection - minProjection) / chunkSize) * chunkSize;
				}

				var ratio = projectionRange <= 0.0 ? 0.0 : (projection - minProjection) / projectionRange;
				bitmapData.setPixel32(x, y, sampleLinear(colors, clamp01(ratio)));
			}
		}

		return bitmapData;
	}

	/**
	 * Samples a color from a multi-stop linear gradient at `0..1`.
	 */
	public static function sampleLinear(colors:Array<Color>, ratio:Float):Color
	{
		if (colors == null || colors.length == 0)
		{
			return cast 0x00000000;
		}

		if (colors.length == 1)
		{
			return cast BitmapDataUtil.normalizeBitmapColor(colors[0]);
		}

		var clampedRatio = clamp01(ratio);
		var scaled = clampedRatio * (colors.length - 1);
		var index = Std.int(Math.floor(scaled));
		if (index >= colors.length - 1)
		{
			return cast BitmapDataUtil.normalizeBitmapColor(colors[colors.length - 1]);
		}

		var localRatio = scaled - index;
		var startColor:Color = cast BitmapDataUtil.normalizeBitmapColor(colors[index]);
		var endColor:Color = cast BitmapDataUtil.normalizeBitmapColor(colors[index + 1]);
		return Color.interpolate(startColor, endColor, localRatio);
	}

	private static inline function project(x:Float, y:Float, directionX:Float, directionY:Float):Float
	{
		return x * directionX + y * directionY;
	}

	private static inline function clamp01(value:Float):Float
	{
		return value < 0.0 ? 0.0 : (value > 1.0 ? 1.0 : value);
	}
}
