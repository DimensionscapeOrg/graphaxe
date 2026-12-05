package scenes;

import gx.display.BlendMode;
import gx.display.Image;
import gx.display.Quad;
import gx.display.Sprite;
import gx.textures.RenderTexture;
import scenes.TypicalScene.SceneWay;

/** Night: lamps are added up in a texture of their own, which darkens what is there; and some things glow in it. **/
class LightScene extends TypicalScene {
	final lamps:Array<Image> = [];
	final dark = new Sprite();
	final night:RenderTexture;
	final things:Array<Image> = [];

	public function new(way:SceneWay) {
		super(way, 13);
		for (i in 0...6) art.add('thing$i', 20, 20, i, i < 3);
		art.add("lamp", 48, 48, 9);
		art.add("glow", 12, 12, 10);
		for (i in 0...many(40)) {
			things.push(TypicalScene.image(art.get('thing${lot.below(6)}'), lot.below(width), lot.below(height)));
			root.addChild(things[i]);
			if (lot.chance(6)) {
				var glow = TypicalScene.image(art.get("glow"), things[i].x + 4, things[i].y + 4, true);
				glow.blendMode = BlendMode.ADD;
				glow.alpha = 0.5;
				root.addChild(glow);
			}
		}
		dark.addChild(new Quad(width, height, 0x303050));
		for (i in 0...many(5)) {
			var lamp = TypicalScene.image(art.get("lamp"), lot.below(width) - 24, lot.below(height) - 24, true);
			lamp.blendMode = BlendMode.ADD;
			lamps.push(lamp);
			dark.addChild(lamp);
		}
		night = new RenderTexture(way.runtime, width, height, true, false, 1);
		var over = TypicalScene.image(night, 0, 0);
		over.blendMode = BlendMode.MULTIPLY;
		root.addChild(over);
	}

	override public function step(n:Int):Void {
		for (i => lamp in lamps) {
			lamp.x += (i + n) % 3 - 1;
			lamp.alpha = 0.6 + 0.05 * ((n + i) % 8);
		}
		for (i => thing in things) if (i % 5 == 0) thing.rotation = n * 0.1;
		night.draw(dark);
	}

	override public function dispose():Void {
		super.dispose();
		dark.dispose();
		night.dispose();
	}
}
