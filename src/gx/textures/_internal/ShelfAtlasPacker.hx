package gx.textures._internal;

import gx.math.Rectangle;

class ShelfAtlasPacker {
	public var pageHeight(default, null):Int;
	public var pageWidth(default, null):Int;

	private var _freeRects:Array<Rectangle> = [];
	private var _nextX:Int = 0;
	private var _nextY:Int = 0;
	private var _rowHeight:Int = 0;

	public function new(pageWidth:Int, pageHeight:Int) {
		this.pageWidth = pageWidth;
		this.pageHeight = pageHeight;
	}

	public function canFit(width:Int, height:Int, padding:Int):Bool {
		if(width<1 || height<1 || padding<0 || width>pageWidth-padding*2 || height>pageHeight-padding*2)return false;
		var totalWidth:Int = width + (padding * 2);
		var totalHeight:Int = height + (padding * 2);
		if (findReusableRectIndex(totalWidth, totalHeight) >= 0) {
			return true;
		}

		var projectedX:Int = _nextX;
		var projectedY:Int = _nextY;
		if (projectedX > 0 && projectedX + totalWidth > pageWidth) {
			projectedX = 0;
			projectedY += _rowHeight;
		}

		return projectedY + totalHeight <= pageHeight;
	}

	public function reserve(width:Int, height:Int, padding:Int):Rectangle {
		if(width<1 || height<1 || padding<0 || width>pageWidth-padding*2 || height>pageHeight-padding*2)return null;
		var totalWidth:Int = width + (padding * 2);
		var totalHeight:Int = height + (padding * 2);
		var reusableIndex = findReusableRectIndex(totalWidth, totalHeight);
		if (reusableIndex >= 0) {
			return reserveFromReusableRect(reusableIndex, width, height, totalWidth, totalHeight, padding);
		}

		if (_nextX > 0 && _nextX + totalWidth > pageWidth) {
			_nextX = 0;
			_nextY += _rowHeight;
			_rowHeight = 0;
		}
		if (_nextY + totalHeight > pageHeight) {
			return null;
		}

		var x:Int = _nextX + padding;
		var y:Int = _nextY + padding;
		_nextX += totalWidth;
		if (totalHeight > _rowHeight) {
			_rowHeight = totalHeight;
		}
		return new Rectangle(x, y, width, height);
	}

	public function release(region:Rectangle, padding:Int):Bool {
		if (region == null || region.width <= 0.0 || region.height <= 0.0) {
			return false;
		}

		var totalRect = new Rectangle(
			region.x - padding,
			region.y - padding,
			region.width + (padding * 2),
			region.height + (padding * 2)
		);
		if (totalRect.x < 0.0 || totalRect.y < 0.0 || totalRect.right > pageWidth || totalRect.bottom > pageHeight) {
			return false;
		}

		addFreeRect(totalRect);
		return true;
	}

	public function reset():Void {
		_freeRects = [];
		_nextX = 0;
		_nextY = 0;
		_rowHeight = 0;
	}

	private function reserveFromReusableRect(index:Int, width:Int, height:Int, totalWidth:Int, totalHeight:Int, padding:Int):Rectangle {
		var freeRect = _freeRects.splice(index, 1)[0];
		if (freeRect == null) {
			return null;
		}

		var rightWidth = Std.int(freeRect.width) - totalWidth;
		if (rightWidth > 0) {
			addFreeRect(new Rectangle(freeRect.x + totalWidth, freeRect.y, rightWidth, totalHeight));
		}

		var bottomHeight = Std.int(freeRect.height) - totalHeight;
		if (bottomHeight > 0) {
			addFreeRect(new Rectangle(freeRect.x, freeRect.y + totalHeight, freeRect.width, bottomHeight));
		}

		return new Rectangle(freeRect.x + padding, freeRect.y + padding, width, height);
	}

	private function findReusableRectIndex(totalWidth:Int, totalHeight:Int):Int {
		var bestIndex = -1;
		var bestArea = 0x7FFFFFFF;

		for (index in 0..._freeRects.length) {
			var rect = _freeRects[index];
			if (rect == null || rect.width < totalWidth || rect.height < totalHeight) {
				continue;
			}

			var area = Std.int(rect.width * rect.height);
			if (area < bestArea) {
				bestArea = area;
				bestIndex = index;
			}
		}

		return bestIndex;
	}

	private function addFreeRect(rect:Rectangle):Void {
		if (rect == null || rect.width <= 0.0 || rect.height <= 0.0) {
			return;
		}

		_freeRects.push(rect);
		normalizeFreeRects();
	}

	private function normalizeFreeRects():Void {
		var changed = true;
		while (changed) {
			changed = false;

			for (i in 0..._freeRects.length) {
				var left = _freeRects[i];
				if (left == null) {
					continue;
				}

				for (j in (i + 1)..._freeRects.length) {
					var right = _freeRects[j];
					if (right == null) {
						continue;
					}

					if (containsRect(left, right)) {
						_freeRects.splice(j, 1);
						changed = true;
						break;
					}
					if (containsRect(right, left)) {
						_freeRects.splice(i, 1);
						changed = true;
						break;
					}

					var merged = mergeAdjacent(left, right);
					if (merged != null) {
						_freeRects[i] = merged;
						_freeRects.splice(j, 1);
						changed = true;
						break;
					}
				}

				if (changed) {
					break;
				}
			}
		}
	}

	private static function containsRect(container:Rectangle, inner:Rectangle):Bool {
		return container.x <= inner.x
			&& container.y <= inner.y
			&& container.right >= inner.right
			&& container.bottom >= inner.bottom;
	}

	private static function mergeAdjacent(left:Rectangle, right:Rectangle):Rectangle {
		if (left.y == right.y && left.height == right.height) {
			if (left.right == right.x) {
				return new Rectangle(left.x, left.y, left.width + right.width, left.height);
			}
			if (right.right == left.x) {
				return new Rectangle(right.x, right.y, right.width + left.width, right.height);
			}
		}

		if (left.x == right.x && left.width == right.width) {
			if (left.bottom == right.y) {
				return new Rectangle(left.x, left.y, left.width, left.height + right.height);
			}
			if (right.bottom == left.y) {
				return new Rectangle(right.x, right.y, right.width, right.height + left.height);
			}
		}

		return null;
	}
}
