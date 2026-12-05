package cases.rendering;

import gx.display.Image;
import gx.textures.DynamicTextureAtlas;
import gx.textures.DynamicTextureAtlasOptions;
import gx.textures.Texture;
import support.GlRig;
import support.PageAudit;
import support.PictureFixture;
import utest.Assert;
import utest.Test;

/** A texture drawn onto another on the card lands where it is put, counted from the top, and so do the edges of a page made there. */
class DrawnOntoWebGlTest extends Test {
	public function testItLandsWhereItIsPut():Void {
		var rig = GlRig.open();
		if (rig == null) {
			Assert.pass();
			return;
		}
		var art = PictureFixture.numbered(16, 8), small = PictureFixture.numbered(5, 3, null, 3), texture:Texture = art.texture();
		rig.runtime.drawTextureToTextureInline(texture, small.texture(), 4, 1);
		var bitmap = rig.context.captureTextureData(texture.data), back = new PictureFixture(16, 8);
		for (y in 0...8) for (x in 0...16) back.set(x, y, bitmap.getPixel32(x, y));
		Assert.isNull(PageAudit.unlike(back, PageAudit.argb(art.paste(small, 4, 1)), 1));
		rig.dispose();
	}

	/** On such a page the edge of a smooth picture is its own: red above, green below. */
	public function testTheEdgesOfASmoothPicture():Void {
		var rig = GlRig.open();
		if (rig == null) {
			Assert.pass();
			return;
		}
		// Red above, green below
		var picture = new PictureFixture(8, 8), atlas = new DynamicTextureAtlas(rig.runtime, new DynamicTextureAtlasOptions(32, 32, 1, 1, GPU));
		for (y in 0...8) for (x in 0...8) picture.set(x, y, y < 4 ? 0xFF0000FF : 0xFF00FF00);
		var image = new Image(atlas.addTexture("a", picture.texture()));
		image.scaleX = image.scaleY = 4;
		var seen = rig.draw(image, 32, 32);
		Assert.equals("FFFF0000", StringTools.hex(seen.get(16, 0), 8));
		Assert.equals("FF00FF00", StringTools.hex(seen.get(16, 31), 8));
		atlas.dispose();
		rig.dispose();
	}
}
