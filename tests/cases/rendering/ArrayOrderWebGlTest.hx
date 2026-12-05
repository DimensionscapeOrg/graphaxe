package cases.rendering;

import gx.display.DisplayObject;
import gx.display.Image;
import gx.display.Sprite;
import gx.textures.TextureArrayFamily;
import gx.textures.TextureSmoothing;
import support.GlRig;
import support.Lot;
import support.PageAudit;
import support.PictureFixture;
import utest.Assert;
import utest.Test;

/** What is drawn from several texture arrays lies over what was added before it, whichever array that is in. **/
class ArrayOrderWebGlTest extends Test {
	static inline var SIZE = 64;

	public function testLaterIsAbove():Void {
		var rig = GlRig.open();
		if (rig == null || !rig.context.supportsTextureArrays()) {
			Assert.pass();
			if (rig != null) rig.dispose();
			return;
		}
		var families = [for (i in 0...3) new TextureArrayFamily("order " + i)], textures = [for (i in 0...6) {
			var picture = PictureFixture.numbered(16, 12, null, i);
			for (p in 0...16 * 12) picture.pixels.set(p * 4 + 3, i < 3 ? 255 : 120);
			var texture = picture.texture();
			families[i % 3].addTexture(texture);
			texture;
		}];
		for (round in 0...20) {
			var lot = new Lot(round + 1), things:Array<DisplayObject> = [for (_ in 0...3 + lot.below(20)) {
				var image = new Image(textures[lot.below(6)]);
				image.textureSmoothing = TextureSmoothing.NONE;
				image.x = lot.below(SIZE - 12);
				image.y = lot.below(SIZE - 10);
				image;
			}];
			var apart = rig.drawApart(things, SIZE, SIZE, 0x203040), scene = new Sprite();
			for (thing in things) scene.addChild(thing);
			var wrong = PageAudit.unlike(rig.draw(scene, SIZE, SIZE, 0x203040), apart, 2);
			Assert.isNull(wrong, 'round $round: $wrong');
			scene.dispose();
		}
		for (texture in textures) texture.dispose();
		rig.dispose();
	}
}
