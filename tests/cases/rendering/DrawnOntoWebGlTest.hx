package cases.rendering;

import gx.display.BitmapData;
import gx.display.Image;
import gx.math.Rectangle;
import gx.rendering.SamplerState;
import gx.textures.DynamicTextureAtlas;
import gx.textures.DynamicTextureAtlasOptions;
import gx.textures.Texture;
import gx.textures.TextureOptions;
import gx.textures.TextureSmoothing;
import support.GlRig;
import support.PageAudit;
import support.PictureFixture;
import utest.Assert;
import utest.Test;

/** A texture drawn onto another on the card lands where it is put, counted from the top, and so do the edges of a page made there. */
class DrawnOntoWebGlTest extends Test {
	static final NEAREST = new SamplerState(TextureSmoothing.NONE);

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

	/** One that lies on its side, or has clear edges that were cut off, or is on a page of another scale, is copied as it is shown. */
	public function testHoweverThePictureLies():Void {
		var rig = GlRig.open();
		if (rig == null) {
			Assert.pass();
			return;
		}
		var sheet = PictureFixture.numbered(16, 16), whole = sheet.texture();
		var ways = [
			"plain" => Texture.fromTexture(whole, new Rectangle(2, 3, 7, 5)),
			"turned" => Texture.fromTexture(whole, new Rectangle(4, 1, 5, 8), null, true),
			"framed" => Texture.fromTexture(whole, new Rectangle(1, 2, 6, 4), new Rectangle(-2, -1, 10, 7)),
			"turned and framed" => Texture.fromTexture(whole, new Rectangle(3, 5, 4, 6), new Rectangle(-1, -2, 9, 8), true),
			"mirrored" => Texture.fromTexture(whole, new Rectangle(2, 3, 7, 5), null, false, true),
			"upside down" => Texture.fromTexture(whole, new Rectangle(2, 3, 7, 5), null, false, false, true)
		];
		for (scale in [1, 2]) for (name => picture in ways) {
			var onto = Texture.fromBitmapData(new BitmapData(32 * scale, 32 * scale, true, 0xFF304050), new TextureOptions(scale)), image = new Image(picture);
			rig.runtime.drawTextureToTextureInline(onto, picture, 5, 4, NEAREST);
			image.textureSmoothing = TextureSmoothing.NONE;
			image.x = 5 * scale;
			image.y = 4 * scale;
			image.scaleX = image.scaleY = scale;
			var wanted = rig.draw(image, 32 * scale, 32 * scale, 0x304050), copy = rig.context.captureTextureData(onto.data);
			var seen = new PictureFixture(32 * scale, 32 * scale);
			for (y in 0...seen.height) for (x in 0...seen.width) seen.set(x, y, copy.getPixel32(x, y));
			Assert.isNull(PageAudit.unlike(seen, wanted, 1), '$name, scale $scale');
			copy.dispose();
			image.dispose();
			onto.dispose();
		}
		whole.dispose();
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
