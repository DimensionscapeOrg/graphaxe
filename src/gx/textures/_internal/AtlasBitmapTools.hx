package gx.textures._internal;

import gx.display.BitmapData;
import gx.math.Point;
import gx.math.Rectangle;
#if (js && html5)
import lime.graphics.Image;
import lime.graphics.ImageBuffer;
import lime.graphics.ImageType;
import lime.utils.UInt8Array;
#end

class AtlasBitmapTools {
	public static function createTransparentBitmapData(width:Int, height:Int):BitmapData {
		#if (js && html5)
		var pixelData:UInt8Array = new UInt8Array(width * height * 4);
		var buffer:ImageBuffer = new ImageBuffer(pixelData, width, height);
		buffer.premultiplied = false;
		buffer.transparent = true;
		var image:Image = new Image(buffer, 0, 0, width, height, null, ImageType.DATA);
		image.transparent = true;
		return BitmapData.fromImage(image, true);
		#else
		return new BitmapData(width, height, true, 0x00000000);
		#end
	}

	public static function blitBitmapData(target:BitmapData, source:BitmapData, destX:Int, destY:Int, padding:Int = 0):Void {
		if (target == null || source == null) {
			return;
		}

		var width:Int = source.width;
		var height:Int = source.height;
		var destPoint = new Point(destX, destY);
		// Packing is replacement, not compositing. Freed slots still contain their prior
		// pixels; source alpha (including zero) and extruded padding must overwrite them.
		target.copyPixels(source, source.rect, destPoint, false);
		extrudeBitmapData(target,source,destX,destY,padding);
	}

	public static function extrudeBitmapData(target:BitmapData,source:BitmapData,destX:Int,destY:Int,padding:Int):Void {
		var width = source.width, height = source.height;

		if (padding <= 0 || width <= 0 || height <= 0) {
			return;
		}

		var leftRect = new Rectangle(0.0, 0.0, 1.0, height);
		var rightRect = new Rectangle(width - 1.0, 0.0, 1.0, height);
		var topRect = new Rectangle(0.0, 0.0, width, 1.0);
		var bottomRect = new Rectangle(0.0, height - 1.0, width, 1.0);
		var topLeftRect = new Rectangle(0.0, 0.0, 1.0, 1.0);
		var topRightRect = new Rectangle(width - 1.0, 0.0, 1.0, 1.0);
		var bottomLeftRect = new Rectangle(0.0, height - 1.0, 1.0, 1.0);
		var bottomRightRect = new Rectangle(width - 1.0, height - 1.0, 1.0, 1.0);
		var edgePoint = new Point();
		var cornerPoint = new Point();

		for (offset in 1...(padding + 1)) {
			edgePoint.x = destX - offset;
			edgePoint.y = destY;
			target.copyPixels(source, leftRect, edgePoint, false);
			edgePoint.x = destX + width - 1 + offset;
			target.copyPixels(source, rightRect, edgePoint, false);
			edgePoint.x = destX;
			edgePoint.y = destY - offset;
			target.copyPixels(source, topRect, edgePoint, false);
			edgePoint.y = destY + height - 1 + offset;
			target.copyPixels(source, bottomRect, edgePoint, false);
		}

		for (offsetX in 1...(padding + 1)) {
			for (offsetY in 1...(padding + 1)) {
				cornerPoint.x = destX - offsetX;
				cornerPoint.y = destY - offsetY;
				target.copyPixels(source, topLeftRect, cornerPoint, false);
				cornerPoint.x = destX + width - 1 + offsetX;
				target.copyPixels(source, topRightRect, cornerPoint, false);
				cornerPoint.x = destX - offsetX;
				cornerPoint.y = destY + height - 1 + offsetY;
				target.copyPixels(source, bottomLeftRect, cornerPoint, false);
				cornerPoint.x = destX + width - 1 + offsetX;
				target.copyPixels(source, bottomRightRect, cornerPoint, false);
			}
		}
	}
}
