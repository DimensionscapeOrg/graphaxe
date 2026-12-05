package scenes;

import gx.display.Image;
import gx.display.Sprite;
import gx.text.BitmapFont;
import gx.text.TextField;
import gx.text.TextFormat;
import scenes.TypicalScene.SceneWay;

/** People of many layers, each with a smooth shadow and a name, who walk about and stand before and behind each other. **/
class CrowdScene extends TypicalScene {
	static inline final POSES = 3;
	static final PARTS = ["body", "legs", "coat", "hair", "hat"];

	final people:Array<Person> = [];

	public function new(way:SceneWay) {
		super(way, 12);
		art.add("shadow", 20, 8, 7);
		for (k in 0...4) for (p => part in PARTS) for (pose in 0...POSES) art.add('$part$k.$pose', 12 + p * 2, 26 - p * 4, 50 + k * 20 + p * 3 + pose);
		for (i in 0...many(14)) {
			var one = new Person();
			one.addChild(TypicalScene.image(art.get("shadow"), -2, 22, true)).alpha = 0.4;
			for (p => part in PARTS) {
				// Not everybody has a coat or a hat
				if (p > 1 && lot.chance(3)) continue;
				var kind = '$part${lot.below(4)}', image = TypicalScene.image(art.get('$kind.0'), 4 - p, 0);
				if (lot.chance(3)) image.color = lot.pick([0xFFC0C0, 0xC0FFC0, 0xC0C0FF]);
				one.addChild(image);
				one.parts.push({image: image, kind: kind});
			}
			var name = new TextField(50, 10, "Name " + i, new TextFormat(BitmapFont.MINI, BitmapFont.NATIVE_SIZE, 0xFFFFFF));
			name.x = -14;
			name.y = -10;
			one.addChild(name);
			one.goes = lot.below(5) - 2;
			one.from = lot.below(width);
			one.x = one.from;
			one.y = lot.below(height - 20);
			people.push(one);
			root.addChild(one);
		}
	}

	override public function step(n:Int):Void {
		for (i => one in people) {
			one.x = ((one.from + n * one.goes) % width + width) % width;
			if (i % 3 == n % 3) one.y = (one.y + 1) % (height - 20);
			var pose = Std.int((n + i) / 4) % POSES;
			if (one.pose != pose) {
				one.pose = pose;
				for (part in one.parts) part.image.texture = art.get('${part.kind}.$pose');
			}
		}
		root.sortChildren((a, b) -> a.y != b.y ? (a.y < b.y ? -1 : 1) : a.x < b.x ? -1 : a.x > b.x ? 1 : 0);
	}
}

private class Person extends Sprite {
	public final parts:Array<{image:Image, kind:String}> = [];
	public var goes:Int = 0;
	public var from:Int = 0;
	public var pose:Int = 0;

	public function new() super();
}
