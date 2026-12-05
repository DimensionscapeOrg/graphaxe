package scenes;

import gx.display.Image;
import gx.display.Quad;
import gx.display.Sprite;
import gx.math.Rectangle;
import gx.text.BitmapFont;
import gx.text.TextField;
import gx.text.TextFormat;
import gx.utils.Align;
import scenes.TypicalScene.SceneWay;

/** Windows over a world: lists that are scrolled under a clip, icons, bars that fill, and numbers that change. **/
class InterfaceScene extends TypicalScene {
	static inline final ROW = 14;

	final world:Array<Image> = [];
	final lists:Array<{rows:Sprite, count:Int}> = [];
	final bars:Array<Quad> = [];
	final numbers:Array<TextField> = [];

	public function new(way:SceneWay) {
		super(way, 14);
		for (i in 0...6) art.add('world$i', 32, 32, i, true);
		for (i in 0...16) art.add('icon$i', 12, 12, 30 + i, i % 2 == 0);
		for (y in 0...Math.ceil(height / 32)) for (x in 0...Math.ceil(width / 32) + 1) {
			var one = TypicalScene.image(art.get('world${lot.below(6)}'), x * 32, y * 32);
			world.push(one);
			root.addChild(one);
		}
		for (at in 0...many(2)) {
			var window = new Sprite(), rows = new Sprite(), clip = new Sprite();
			window.x = 4 + at % Std.int(width / 92) * 92;
			window.y = 4 + (Std.int(at / Std.int(width / 92)) * 100) % (height - 40);
			window.addChild(new Quad(86, 92, 0x202028)).alpha = 0.8;
			window.addChild(new Quad(86, 11, 0x405080));
			// One letter font of the library's own and one of the system's, as interfaces have
			window.addChild(label("Window " + at, 3, 2, BitmapFont.MINI, BitmapFont.NATIVE_SIZE));
			for (r in 0...12) {
				rows.addChild(TypicalScene.image(art.get('icon${lot.below(16)}'), 2, r * ROW + 1));
				rows.addChild(label('Thing $r', 18, r * ROW, r % 2 == 0 ? "_sans" : BitmapFont.MINI, r % 2 == 0 ? 11 : BitmapFont.NATIVE_SIZE));
			}
			clip.y = 14;
			clip.clipRect = new Rectangle(0, 0, 80, 60);
			clip.addChild(rows);
			window.addChild(clip);
			lists.push({rows: rows, count: 12});
			var bar = new Quad(80, 5, 0xC04040), number = label("0", 3, 81, BitmapFont.MINI, BitmapFont.NATIVE_SIZE);
			bar.x = 3;
			bar.y = 77;
			bars.push(bar);
			numbers.push(number);
			window.addChild(bar);
			window.addChild(number);
			root.addChild(window);
		}
	}

	override public function step(n:Int):Void {
		for (i => one in world) one.x -= n > 0 ? 1 : 0;
		for (i => list in lists) list.rows.y = -((n * 2 + i * 5) % (list.count * ROW - 60));
		for (i => bar in bars) bar.scaleX = ((n * 3 + i * 17) % 100 + 1) / 100;
		for (i => number in numbers) if ((n + i) % 3 == 0) number.text = n * 7 + " of " + (100 + i);
	}

	static function label(text:String, x:Float, y:Float, font:String, size:Float):TextField {
		var made = new TextField(64, 13, text, new TextFormat(font, size, 0xFFFFFF, Align.LEFT, Align.TOP));
		made.x = x;
		made.y = y;
		return made;
	}
}
