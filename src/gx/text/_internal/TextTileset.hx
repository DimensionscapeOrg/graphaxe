package gx.text._internal;

import gx.display.BitmapData;
import gx.math.Rectangle;

class TextTileset {
	public var bitmapData:BitmapData;
	public var numRects(get, never):Int;

	private var _rects:Array<Rectangle>;

	public function new(bitmapData:BitmapData, ?rects:Array<Rectangle>) {
		this.bitmapData = bitmapData;
		_rects = rects != null ? [for (rect in rects) rect != null ? rect.clone() : null] : [];
	}

	public function addRect(rect:Rectangle):Int {
		_rects.push(rect != null ? rect.clone() : null);
		return _rects.length - 1;
	}

	public function getRect(index:Int):Rectangle {
		if (index < 0 || index >= _rects.length) {
			return null;
		}

		return _rects[index];
	}

	public function dispose():Void {
		bitmapData = null;
		_rects = [];
	}

	private function get_numRects():Int {
		return _rects.length;
	}
}
