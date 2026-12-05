package scenes;

import gx.display.Image;
import scenes.TypicalScene.SceneWay;

/** One walks through a world too large to hold: what comes into view brings its pictures, and what is left behind takes them away. **/
class WalkScene extends TypicalScene {
	static inline final COLUMN = 32;

	/** What stands in each column of the world, and how many use each picture. **/
	final columns = new Map<Int, Array<{image:Image, id:String}>>();
	final uses = new Map<String, Int>();

	public function new(way:SceneWay) super(way, 16);

	override public function step(n:Int):Void {
		var left = n * 6, first = Std.int(left / COLUMN), last = Std.int((left + width) / COLUMN);
		root.x = -left;
		for (at in [for (at in columns.keys()) at]) if (at < first) {
			for (one in columns[at]) {
				one.image.removeFromParent();
				one.image.dispose();
				if (--uses[one.id] == 0) {
					uses.remove(one.id);
					art.remove(one.id);
				}
			}
			columns.remove(at);
		}
		for (at in first...last + 1) if (!columns.exists(at)) {
			// The same column is the same whenever one comes by
			var here = new support.Lot(at * 31 + 5), things = [];
			for (_ in 0...many(4)) {
				// Each land of ten columns has pictures of its own, and all have some
				var kind = here.chance(4) ? here.below(6) : 10 + Std.int(at / 10) * 20 + here.below(20), id = 'kind$kind';
				if (!art.has(id)) art.add(id, 8 + (kind * 7) % 33, 8 + (kind * 11) % 29, kind);
				uses[id] = (uses[id] == null ? 0 : uses[id]) + 1;
				var image = TypicalScene.image(art.get(id), at * COLUMN + here.below(COLUMN), here.below(height), here.chance(3));
				things.push({image: image, id: id});
				root.addChild(image);
			}
			columns[at] = things;
		}
	}
}
