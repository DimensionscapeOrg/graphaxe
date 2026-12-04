package gx.textures._internal;

import gx.math.Rectangle;
import gx.utils.TimeTools;

/**
	Empties the emptiest page of a tree into the others and has it dropped, a little at a time (`TextureTree.tidy`). Where no
	page can be, it empties a texture array whose pages fit in the others.

	Whether the others have room for all of a page is tried on copies of their packers, so until something is copied nothing
	is taken from anyone. Then each picture gets its place, is copied, and is drawn from there as soon as all of it is.
**/
@:access(gx.textures.TextureTree)
@:access(gx.textures.TextureBook)
@:access(gx.textures.DynamicTextureAtlas)
@:access(gx.textures.TextureData)
class TextureTreeTidier {
	/** The most that is copied between two looks at the clock. **/
	private static inline final STEP_BYTES = 65536;

	/** The page that is being emptied, or null. **/
	public var page(default, null):TextureTreePage;

	private var _tree:TextureTree;
	private var _source:DynamicTextureAtlas;
	private var _targets:Array<TextureTreePage> = [];
	/** Where the page's pictures lie, tallest first. **/
	private var _places:Array<DynamicTextureAtlasPlace> = [];
	/** The targets' packers with those in that were tried, and how many were; null once all have room. **/
	private var _rooms:Array<ShelfAtlasPacker>;
	private var _tried:Int = 0;
	/** The pages of a texture array that is given up go to new ones, each made when the first is known to fit. **/
	private var _made:TextureTreePage;
	private var _remakes:Bool = false;

	/** How many of the pictures have been moved, and where the next one is on its way to. **/
	private var _moved:Int = 0;
	private var _to:Rectangle;
	private var _toPage:TextureTreePage;
	/** How many of its rows were copied, with those of its edge, and the revision of the page's pixels then. **/
	private var _rows:Int = 0;
	private var _revision:Int = 0;

	/** Pages that can't be emptied as the tree is arranged now, and its `arrangement` then. **/
	private var _refused:Array<String> = [];
	private var _refusedAt:Int = -1;
	private var _settledAt:Int = -1;
	/** The tree's `arrangement` as it was left, and when somebody else changed it. **/
	private var _leftAt:Int = -1;
	private var _changedAt:Float = 0.0;

	public function new(tree:TextureTree) {
		_tree = tree;
	}

	/** @return Whether there may be more to do now. **/
	public function advance(maxMilliseconds:Float, maxBytes:Int):Bool {
		var now = TimeTools.nowMicroseconds();
		if (_leftAt != _tree.arrangement) _changedAt = now;
		var more = work(now, now + maxMilliseconds * 1000.0, maxBytes);
		_leftAt = _tree.arrangement;
		return more;
	}

	private function work(now:Float, deadline:Float, maxBytes:Int):Bool {
		var left = maxBytes;
		while (true) {
			if (page == null) {
				if (_settledAt == _tree.arrangement) return false;
				// What comes or goes is seldom alone
				if (now - _changedAt < _tree.options.tidyRestSeconds * 1000000.0) return false;
				if (!choosePage() && !chooseFamily()) {
					_settledAt = _tree.arrangement;
					return false;
				}
			} else if (_rooms != null) {
				if (_tried == _places.length) commit();
				else if (!tryNext()) refuse();
			} else if (_moved < _places.length) {
				// A row at least in each call, so that it gets on
				if (left <= 0 || (left < maxBytes && left < rowBytes())) return true;
				left -= copyNext(left);
				// By someone who was told of the move
				if (_tree.disposed) return false;
			} else {
				finish();
				return !_tree.disposed;
			}
			if (TimeTools.nowMicroseconds() >= deadline) return true;
		}
	}

	/** Stops, if `page` is part of what it is doing. What was moved stays where it is. **/
	public function release(page:TextureTreePage):Void {
		if (this.page != null && (this.page == page || _targets.indexOf(page) >= 0)) abandon();
	}

	public function abandon():Void {
		if (page == null) return;
		if (_to != null && _toPage.active) (cast _toPage.atlas : DynamicTextureAtlas).pagePacker.release(_to, _tree.options.padding);
		var made = _made;
		forget();
		if (made != null && made.active && made.entryCount == 0) _tree.dropManagedPage(made);
	}

	/** Stops where the pages are gone, or are about to be. **/
	public function forget():Void {
		page = null;
		_source = null;
		_targets = [];
		_places = [];
		_rooms = null;
		_made = null;
		_remakes = false;
		_to = null;
		_toPage = null;
		_tried = _moved = _rows = 0;
		var book = _tree.getDefaultBook();
		if (book != null) book.closingFamily = null;
	}

	private function choosePage():Bool {
		if (_refusedAt != _tree.arrangement) {
			_refusedAt = _tree.arrangement;
			_refused = [];
		}
		var pages = getPages(), free = 0.0;
		for (page in pages) free += 1.0 - (cast page.atlas : DynamicTextureAtlas).occupancy;
		pages.sort(byOccupancy);
		for (candidate in pages) {
			var taken = (cast candidate.atlas : DynamicTextureAtlas).occupancy;
			// The others are fuller still
			if (taken > free - (1.0 - taken) - _tree.options.tidySpareRoom) return false;
			if (_refused.indexOf(candidate.id) >= 0 || isPinned(candidate)) continue;
			// The fullest first, so that those with the most room can be emptied themselves
			var targets = pages.filter(other -> other != candidate);
			targets.reverse();
			begin(candidate, targets, [for (target in targets) (cast target.atlas : DynamicTextureAtlas).pagePacker.copy()]);
			return true;
		}
		return false;
	}

	/** As many arrays as there need be: one that is nearly empty takes as much of the graphics card's memory as a full one. **/
	private function chooseFamily():Bool {
		var book = _tree.getDefaultBook(), family = book.findFamilyToEmpty();
		if (family == null) return false;
		var inFamily = [for (page in getPages()) if (page.texture.data.arrayFamily == family) page];
		if (inFamily.length == 0 || inFamily.length < book.countPagesIn(family)) return false;
		for (candidate in inFamily) if (_refused.indexOf(FAMILY + candidate.id) >= 0 || isPinned(candidate)) return false;
		inFamily.sort(byOccupancy);
		// Its pages are too full for the others, so each goes to a new one, if it has room for them laid out anew
		begin(inFamily[0], [], [new ShelfAtlasPacker(_tree.options.pageWidth, _tree.options.pageHeight)]);
		_remakes = true;
		return true;
	}

	private static inline final FAMILY = "family/";

	private function begin(candidate:TextureTreePage, targets:Array<TextureTreePage>, rooms:Array<ShelfAtlasPacker>):Void {
		page = candidate;
		_source = cast candidate.atlas;
		_places = _source.getPlaces();
		_targets = targets;
		_rooms = rooms;
	}

	private function getPages():Array<TextureTreePage> {
		var pages:Array<TextureTreePage> = [];
		for (page in _tree.pages) if (page.managed && page.atlas != null && Std.isOfType(page.atlas, DynamicTextureAtlas)) pages.push(page);
		return pages;
	}

	private static function byOccupancy(a:TextureTreePage, b:TextureTreePage):Int {
		var left = (cast a.atlas : DynamicTextureAtlas).occupancy, right = (cast b.atlas : DynamicTextureAtlas).occupancy;
		return left != right ? (left < right ? -1 : 1) : a.index - b.index;
	}

	private function isPinned(page:TextureTreePage):Bool
		return (cast page.atlas : DynamicTextureAtlas).isBeingWritten() || _tree.pageHasRetainedEntries(page);

	/** Whether there is room for one more of the page's pictures. **/
	private function tryNext():Bool {
		var place = _places[_tried++];
		if (!_source.holdsPlace(place)) return true;
		for (room in _rooms) if (room.reserve(place.width, place.height, _tree.options.padding) != null) return true;
		return false;
	}

	/** There is room for all of them. **/
	private function commit():Void {
		_rooms = null;
		if (!_remakes) return;
		_tree.getDefaultBook().closingFamily = page.texture.data.arrayFamily;
		_made = _tree.createManagedRuntimePage();
		_targets = [_made];
	}

	private function refuse():Void {
		_refused.push(_remakes ? FAMILY + page.id : page.id);
		abandon();
	}

	private function rowBytes():Int return (_places[_moved].width + _tree.options.padding * 2) * 4;

	/** Copies some rows of the next picture, and has it drawn from its new place once it has all of them. @return How many bytes it copied. **/
	private function copyNext(maxBytes:Int):Int {
		var place = _places[_moved], padding = _tree.options.padding, from = _source.texture.data;
		if (!_source.holdsPlace(place)) {
			// It is gone meanwhile
			if (_to != null) (cast _toPage.atlas : DynamicTextureAtlas).pagePacker.release(_to, padding);
			next();
			return 0;
		}
		for (target in _targets) {
			if (_to != null) break;
			if (!target.active) continue;
			_to = (cast target.atlas : DynamicTextureAtlas).pagePacker.reserve(place.width, place.height, padding);
			_toPage = target;
		}
		if (_to == null) {
			// Something else has come to where it would have gone
			refuse();
			return 0;
		}
		var x = place.x - padding, y = place.y - padding, width = place.width + padding * 2, height = place.height + padding * 2;
		if (_rows > 0 && from.contentRevision != _revision) {
			// It has other pixels now, or some other picture on the page has
			var changed = from.__dirtyPixelsSince(_revision);
			if (changed == null || changed.intersects(new Rectangle(x, y, width, height))) _rows = 0;
		}
		_revision = from.contentRevision;
		var budget = maxBytes < STEP_BYTES ? maxBytes : STEP_BYTES, rows = Std.int(budget / (width * 4));
		if (rows < 1) rows = 1;
		if (rows > height - _rows) rows = height - _rows;
		_toPage.texture.data.__copyPixelRegion(from, x, y + _rows, Std.int(_to.x) - padding, Std.int(_to.y) - padding + _rows, width, rows);
		_rows += rows;
		if (_rows == height) {
			var to = _to, target = _toPage, source = page;
			next();
			_tree.moveEntries(source, _source.giveTo(cast target.atlas, place, to), target);
		}
		return rows * width * 4;
	}

	private function next():Void {
		_moved++;
		_to = null;
		_toPage = null;
		_rows = 0;
	}

	private function finish():Void {
		var emptied = page;
		forget();
		if (emptied.active && emptied.entryCount == 0) _tree.dropManagedPage(emptied);
	}
}
