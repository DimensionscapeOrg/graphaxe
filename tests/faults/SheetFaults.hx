package faults;

import gx.assets.AssetManager;
import gx.textures.TextureTree;
import gx.textures.TextureTreeOptions;
import support.ArtBackend;
import support.PictureFixture;
import utest.Assert;
import utest.Test;

/**
 * A sheet comes in two files. When the picture arrives and the list of what is on it doesn't, `TextureTree.loadAtlas` tells
 * of it, but never lets go of the picture: `cleanupTempAtlas` takes the texture from the asset manager without disposing it,
 * trusting the atlas to do that, and there is no atlas.
 */
class SheetFaults extends Test {
	public function testAPictureWithoutItsListIsLetGoOf():Void {
		for (backwards in [false, true]) {
			var files = new ArtBackend(), assets = new AssetManager(files), tree = new TextureTree(assets, new TextureTreeOptions(32, 32, 1, 1, null, CPU, STANDARD, HYBRID)), told = 0;
			files.pictures.set("page.png", PictureFixture.numbered(32, 32));
			files.later = true;
			tree.loadAtlas("c", "page.png", "none.xml", null, _ -> told++);
			for (_ in 0...3) files.arrive(backwards);
			Assert.equals(1, told);
			for (texture in files.textures) Assert.isTrue(texture.data == null || texture.data.disposed, 'the picture is still held, the list ${backwards ? "first" : "last"}');
			tree.dispose();
			assets.dispose();
		}
	}
}
