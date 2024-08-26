package gx.textures._internal;

import gx.math.Rectangle;

/** Bounded, non-consuming history: independent render contexts can catch up at different times. */
class PixelUpdateJournal {
	private var fullRevision:Int = 0;
	public var revision(default,null):Int = 0;
	private var changes:Array<{revision:Int, rect:Rectangle}> = [];
	public function new() {}
	public function reset(revision:Int):Void { this.revision = fullRevision = revision; changes = []; }
	public function record(revision:Int, rect:Rectangle):Void {
		this.revision = revision;
		changes.push({revision:revision, rect:rect.clone()});
		if (changes.length > 64) changes.shift();
	}
	/** Null means a full refresh is required (replacement, missing history, or no changes). */
	public function since(revision:Int):Rectangle {
		if (revision < fullRevision || changes.length == 0 || revision < changes[0].revision - 1) return null;
		var result:Rectangle = null;
		for (change in changes) if (change.revision > revision) {
			if (result == null) result = change.rect.clone();
			else {
				var right = Math.max(result.right, change.rect.right), bottom = Math.max(result.bottom, change.rect.bottom);
				result.x = Math.min(result.x, change.rect.x); result.y = Math.min(result.y, change.rect.y);
				result.width = right - result.x; result.height = bottom - result.y;
			}
		}
		return result;
	}
}
