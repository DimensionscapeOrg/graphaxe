package gx.textures._internal;

import gx.math.Rectangle;

/**
	Finds room on a page in rows. A picture goes beside the last one, and a row is as high as its highest. A row that is full
	gives back what its pictures left empty, the end of it and what is under the shorter ones, and a picture that goes gives
	back its own room. What was given back is taken before the page is.

	Finding room is one look at each free rectangle, so pictures can come in the middle of a game. Pictures of one size lie
	in rows from the top left, as a grid does.
**/
class ShelfAtlasPacker {
	public var pageHeight(default, null):Int;
	public var pageWidth(default, null):Int;
	/** How many pixels of the page are taken, padding and all. **/
	public var usedArea(default, null):Int = 0;

	/** What is free above the open row and in it. No two overlap, and none could be one with another. **/
	private var _free:Array<PageSpan> = [];
	/** The pictures of the open row, whether or not they are still there. **/
	private var _row:Array<PageSpan> = [];
	private var _nextX:Int = 0;
	private var _nextY:Int = 0;
	private var _rowHeight:Int = 0;
	/** What `findFree` was last asked for and found, as long as `_free` is the same: it is asked before room is taken as well. **/
	private var _askedWidth:Int = 0;
	private var _askedHeight:Int = 0;
	private var _answer:PageSpan;

	public function new(pageWidth:Int, pageHeight:Int) {
		this.pageWidth = pageWidth;
		this.pageHeight = pageHeight;
	}

	public function canFit(width:Int, height:Int, padding:Int):Bool {
		if (width < 1 || height < 1 || padding < 0) return false;
		var totalWidth = width + padding * 2, totalHeight = height + padding * 2;
		if (totalWidth > pageWidth || totalHeight > pageHeight) return false;
		if (findFree(totalWidth, totalHeight) != null || fitsRow(totalWidth, totalHeight)) return true;
		if (_nextY + _rowHeight + totalHeight <= pageHeight) return true;
		// No row will hold it, so there is no use in keeping one open
		return closePage() && findFree(totalWidth, totalHeight) != null;
	}

	/** Takes room for a picture with `padding` round it. @return Where the picture goes, or null when there is no room. **/
	public function reserve(width:Int, height:Int, padding:Int):Rectangle {
		if (!canFit(width, height, padding)) return null;
		var totalWidth = width + padding * 2, totalHeight = height + padding * 2;
		var span = findFree(totalWidth, totalHeight);
		if (span == null && !fitsRow(totalWidth, totalHeight)) {
			closeRow();
			span = findFree(totalWidth, totalHeight);
		}
		var x = _nextX, y = _nextY;
		if (span != null) {
			x = span.x;
			y = span.y;
			_free.remove(span);
			_askedWidth = 0;
			give(x + totalWidth, y, span.right, y + totalHeight);
			give(x, y + totalHeight, span.right, span.bottom);
		} else {
			_row.push(new PageSpan(x, y, x + totalWidth, y + totalHeight));
			_nextX += totalWidth;
			if (totalHeight > _rowHeight) _rowHeight = totalHeight;
		}
		usedArea += totalWidth * totalHeight;
		return new Rectangle(x + padding, y + padding, width, height);
	}

	/** Gives back what `reserve` returned. @return Whether it can have been taken. **/
	public function release(region:Rectangle, padding:Int):Bool {
		if (region == null || region.width <= 0.0 || region.height <= 0.0) return false;
		var x = Std.int(region.x) - padding, y = Std.int(region.y) - padding;
		var right = Std.int(region.right) + padding, bottom = Std.int(region.bottom) + padding, area = (right - x) * (bottom - y);
		if (x < 0 || y < 0 || right > pageWidth || bottom > pageHeight || area > usedArea) return false;
		// Nor can what no row has taken yet, or what is free already
		if (bottom > _nextY + _rowHeight || (bottom > _nextY && right > _nextX)) return false;
		for (span in _free) if (span.x < right && x < span.right && span.y < bottom && y < span.bottom) return false;
		usedArea -= area;
		// An empty page is as good as a new one
		if (usedArea == 0) reset();
		else give(x, y, right, bottom);
		return true;
	}

	public function reset():Void {
		_free = [];
		_row = [];
		_nextX = _nextY = _rowHeight = usedArea = _askedWidth = 0;
	}

	/** @return Another packer of a page with the same room, for trying what fits. **/
	public function copy():ShelfAtlasPacker {
		var other = new ShelfAtlasPacker(pageWidth, pageHeight);
		// The spans themselves never change
		other._free = _free.copy();
		other._row = _row.copy();
		other._nextX = _nextX;
		other._nextY = _nextY;
		other._rowHeight = _rowHeight;
		other.usedArea = usedArea;
		return other;
	}

	private inline function fitsRow(width:Int, height:Int):Bool return _nextX + width <= pageWidth && _nextY + height <= pageHeight;

	/** The smallest free rectangle that holds this much: of two alike the higher one, or the one further left. **/
	private function findFree(width:Int, height:Int):PageSpan {
		if (width == _askedWidth && height == _askedHeight) return _answer;
		// What had no room for less has none for this
		if (_answer == null && _askedWidth > 0 && width >= _askedWidth && height >= _askedHeight) return null;
		var best:PageSpan = null, least = 0;
		for (span in _free) {
			var across = span.right - span.x, down = span.bottom - span.y;
			if (across < width || down < height) continue;
			var area = across * down;
			if (best == null || area < least || (area == least && (span.y < best.y || (span.y == best.y && span.x < best.x)))) {
				best = span;
				least = area;
			}
		}
		_askedWidth = width;
		_askedHeight = height;
		return _answer = best;
	}

	/** Gives back what the row's pictures left of it, and begins the next one under it. **/
	private function closeRow():Void {
		var bottom = _nextY + _rowHeight;
		give(_nextX, _nextY, pageWidth, bottom);
		for (taken in _row) give(taken.x, taken.bottom, taken.right, bottom);
		_row.resize(0);
		_nextX = _rowHeight = 0;
		_nextY = bottom;
	}

	/** Gives back all that no row has taken, for pictures that are too large for another row. @return Whether there was any. **/
	private function closePage():Bool {
		if (_nextY >= pageHeight) return false;
		// The end of the row goes down to the foot of the page
		var right = _nextX, bottom = _nextY + _rowHeight;
		give(right, _nextY, pageWidth, pageHeight);
		_nextX = pageWidth;
		closeRow();
		give(0, bottom, right, pageHeight);
		_nextY = pageHeight;
		return true;
	}

	/** Adds free room, as one with any that it makes a rectangle with. **/
	private function give(x:Int, y:Int, right:Int, bottom:Int):Void {
		if (right <= x || bottom <= y) return;
		_askedWidth = 0;
		var i = 0;
		while (i < _free.length) {
			var span = _free[i];
			var beside = span.y == y && span.bottom == bottom && (span.right == x || span.x == right);
			if (!beside && !(span.x == x && span.right == right && (span.bottom == y || span.y == bottom))) {
				i++;
				continue;
			}
			if (span.x < x) x = span.x;
			if (span.y < y) y = span.y;
			if (span.right > right) right = span.right;
			if (span.bottom > bottom) bottom = span.bottom;
			// It is larger now, and may be one with some that were passed
			_free[i] = _free[_free.length - 1];
			_free.pop();
			i = 0;
		}
		_free.push(new PageSpan(x, y, right, bottom));
	}
}

private class PageSpan {
	public final x:Int;
	public final y:Int;
	public final right:Int;
	public final bottom:Int;

	public function new(x:Int, y:Int, right:Int, bottom:Int) {
		this.x = x;
		this.y = y;
		this.right = right;
		this.bottom = bottom;
	}
}
