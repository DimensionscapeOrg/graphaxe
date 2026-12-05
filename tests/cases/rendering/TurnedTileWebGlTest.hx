package cases.rendering;

import gx.display.Image;
import gx.display.TileFlags;
import gx.display.TileMap;
import gx.math.Rectangle;
import gx.textures.Texture;
import gx.textures.TextureSmoothing;
import gx.textures.Tileset;
import support.GlRig;
import support.PageAudit;
import support.PictureFixture;
import utest.Assert;
import utest.Test;

/** A tile is drawn as its picture lies on its page: on its side, or trimmed of its clear edge. */
class TurnedTileWebGlTest extends Test {
	/** An atlas may have a picture lie on its side. An `Image` of it stands upright, and a tile doesn't. */
	public function testAPictureOnItsSideInItsAtlas():Void {
		var page = PictureFixture.numbered(16, 16), texture = page.texture(), turned = Texture.fromTexture(texture, new Rectangle(2, 3, 6, 6), null, true);
		check(turned, 0, seen -> seen);
	}

	/** Trimmed of its clear edge, a picture is still as wide as it was, and turned over its edge is on the other side. */
	public function testATrimmedPictureTurnedOver():Void {
		var page = PictureFixture.numbered(16, 16), trimmed = Texture.fromTexture(page.texture(), new Rectangle(0, 0, 4, 6), new Rectangle(0, 0, 6, 6));
		check(trimmed, TileFlags.FLIP_X, seen -> seen.mirrored(true, false));
	}

	/** The tile against an `Image` of the same texture. **/
	static function check(texture:Texture, flags:TileFlags, as:PictureFixture->PictureFixture):Void {
		var rig = GlRig.open(), map = new TileMap(6, 6), tiles = new Tileset(), image = new Image(texture);
		if (rig == null) {
			Assert.pass();
			return;
		}
		image.textureSmoothing = map.textureSmoothing = TextureSmoothing.NONE;
		tiles.addTile(0, texture);
		map.addLayer("a", tiles).setTile(0, 0, 0, flags);
		var should = as(rig.draw(image, 6, 6));
		Assert.isNull(PageAudit.unlike(rig.draw(map, 6, 6), should, 1));
		map.dispose();
		image.dispose();
		rig.dispose();
	}
}
