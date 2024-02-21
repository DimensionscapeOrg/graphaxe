package gx.utils;

import gx.display.BitmapData;
import gx.math.Point;
import gx.math.Rectangle;

/**
 * Convenience helpers for common `BitmapData` workflows.
 *
 * These helpers stay Graphaxe-native and operate directly on
 * `gx.display.BitmapData` instead of mixing in display-object concerns.
 */
class BitmapDataUtil
{
	/**
	 * Creates a solid-color bitmap.
	 *
	 * RGB-only colors are treated as opaque for convenience.
	 */
	public static inline function createSolid(width:Int, height:Int, color:Color, transparent:Bool = true):BitmapData
	{
		return new BitmapData(width, height, transparent, normalizeBitmapColor(color));
	}

	/**
	 * Clears the entire bitmap to a raw ARGB color.
	 */
	public static function clear(bitmapData:BitmapData, color:Int = 0x00000000):BitmapData
	{
		if (bitmapData == null) return null;
		bitmapData.fillRect(bitmapData.rect, color);
		return bitmapData;
	}

	/**
	 * Fills an optional rectangle with a color.
	 *
	 * RGB-only colors are treated as opaque for convenience.
	 */
	public static function fill(bitmapData:BitmapData, color:Color, ?fillRect:Rectangle):BitmapData
	{
		if (bitmapData == null) return null;
		bitmapData.fillRect(fillRect != null ? fillRect : bitmapData.rect, normalizeBitmapColor(color));
		return bitmapData;
	}

	/**
	 * Copies pixels from one bitmap into another.
	 */
	public static function copyInto(destination:BitmapData, source:BitmapData, ?sourceRect:Rectangle, ?destPoint:Point, mergeAlpha:Bool = false):BitmapData
	{
		if (destination == null || source == null) return destination;
		destination.copyPixels(source, sourceRect != null ? sourceRect : source.rect, destPoint != null ? destPoint : new Point(), mergeAlpha);
		return destination;
	}

	/**
	 * Clones a region from a source bitmap into a new bitmap.
	 */
	public static function cloneRegion(source:BitmapData, ?sourceRect:Rectangle, transparent:Bool = true):BitmapData
	{
		if (source == null) return null;

		var rect = sourceRect != null ? sourceRect.clone() : source.rect.clone();
		if (rect.width <= 0.0 || rect.height <= 0.0)
		{
			return new BitmapData(1, 1, transparent, 0x00000000);
		}

		var clone = new BitmapData(Std.int(Math.ceil(rect.width)), Std.int(Math.ceil(rect.height)), transparent, 0x00000000);
		clone.copyPixels(source, rect, new Point());
		return clone;
	}

	/**
	 * Disposes a bitmap when it no longer matches the requested size.
	 *
	 * Returns the original bitmap when its size already matches.
	 */
	public static function disposeIfSizeDiffers(bitmapData:BitmapData, width:Int, height:Int):BitmapData
	{
		if (bitmapData != null && (bitmapData.width != width || bitmapData.height != height))
		{
			bitmapData.dispose();
			return null;
		}

		return bitmapData;
	}

	/**
	 * Converts a color into a bitmap pixel value.
	 *
	 * Colors without an explicit alpha channel are treated as opaque.
	 */
	public static inline function normalizeBitmapColor(color:Color):Int
	{
		var packed:Int = color;
		return (packed & 0xFF000000) == 0 ? (0xFF000000 | packed) : packed;
	}
}
