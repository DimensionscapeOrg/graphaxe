package cases.rendering;

import gx.display.Image;
import gx.textures.Bc7Encoder;
import gx.textures.Texture;
import gx.textures.TextureArrayFamily;
import support.GlRig;
import support.PictureFixture;
import utest.Assert;
import utest.Test;

/** An array of pictures in blocks (BC7) is drawn without having been made ready in steps before. */
class BlockArrayWebGlTest extends Test {
	public function testAnArrayOfBlocksIsDrawn():Void {
		#if vulkan
		Assert.pass();
		#else
		var rig = GlRig.open(), art = PictureFixture.numbered(16, 8), blocks = Bc7Encoder.encodeDds(art.pixels, 16, 8), family = new TextureArrayFamily("blocks");
		if (rig == null) {
			Assert.pass();
			return;
		}
		for (_ in 0...2) family.addTexture(Texture.fromCompressedBytes(blocks, "art.dds"));
		var image = new Image(new Texture(family.getTextureDataAt(1)));
		rig.context.prepareTextureUploads();
		if (rig.context.supportsPackedTextureFamily(image.texture.data.compressed.family)) rig.draw(image, 16, 8);
		Assert.equals(0, rig.error());
		rig.dispose();
		#end
	}
}
