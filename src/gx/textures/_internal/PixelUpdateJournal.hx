package gx.textures._internal;

import gx.math.Rectangle;

/** Bounded, non-consuming history: independent render contexts can catch up at different times. */
class PixelUpdateJournal {
	/** Changes kept apart. Past this many, the two oldest become one. */
	private static inline final MAX_CHANGES = 256;
	/** The most uploads one refresh is made of. */
	private static inline final MAX_REGIONS = 32;
	/** Sending this many pixels that didn't change costs less than another upload. */
	private static inline final SPARE_PIXELS = 4096;

	private var fullRevision:Int = 0;
	public var revision(default,null):Int = 0;
	private var changes:Array<{revision:Int, rect:Rectangle}> = [];
	public function new() {}
	public function reset(revision:Int):Void { this.revision = fullRevision = revision; changes = []; }
	public function record(revision:Int, rect:Rectangle):Void {
		this.revision = revision;
		changes.push({revision:revision, rect:rect.clone()});
		if (changes.length > MAX_CHANGES) {
			var oldest = changes.shift();
			include(changes[0].rect, oldest.rect);
		}
	}
	/** One rectangle round every change. Null means a full refresh is required (replacement, or no changes). */
	public function since(revision:Int):Rectangle {
		if (revision < fullRevision) return null;
		var result:Rectangle = null;
		for (change in changes) if (change.revision > revision) {
			if (result == null) result = change.rect.clone();
			else include(result, change.rect);
		}
		return result;
	}
	/**
		What to upload: as `since`, but changes far apart are given apart, so that what lies between them isn't sent.
	**/
	public function regionsSince(revision:Int):Array<Rectangle> {
		var all = since(revision);
		if (all == null) return null;
		var regions:Array<Rectangle> = [], sent = 0.0;
		for (change in changes) if (change.revision > revision) {
			var rect = change.rect, nearest:Rectangle = null, least = 0.0;
			for (region in regions) {
				var spare = (Math.max(region.right, rect.right) - Math.min(region.x, rect.x)) * (Math.max(region.bottom, rect.bottom) - Math.min(region.y, rect.y))
					- region.width * region.height - rect.width * rect.height;
				if (nearest == null || spare < least) { nearest = region; least = spare; }
			}
			if (nearest != null && (least <= SPARE_PIXELS || regions.length == MAX_REGIONS)) include(nearest, rect);
			else regions.push(rect.clone());
		}
		for (region in regions) sent += region.width * region.height;
		return sent < all.width * all.height ? regions : [all];
	}
	private static function include(rect:Rectangle, other:Rectangle):Void {
		var right = Math.max(rect.right, other.right), bottom = Math.max(rect.bottom, other.bottom);
		rect.x = Math.min(rect.x, other.x); rect.y = Math.min(rect.y, other.y);
		rect.width = right - rect.x; rect.height = bottom - rect.y;
	}
}
