package faults;

import gx.display.Sprite;
import gx.display.TileMap;
import gx.textures.TextureSmoothing;
import gx.textures.Tileset;
import support.GlRig;
import support.PageAudit;
import support.PictureFixture;
import utest.Assert;
import utest.Test;

/** How a map is smoothed, and the inset of its tiles, should count from the next frame on. A map that was drawn before keeps what it had. */
class TileMapFaults extends Test {
	public function testSmoothing():Void check(map -> map.textureSmoothing = TextureSmoothing.NONE);

	public function testInset():Void check(map -> map.subTextureInset = 0.5);

	function check(change:TileMap->Void):Void {
		var rig = GlRig.open(0, "webgl2", 32);
		if (rig == null) return;
		var page = PictureFixture.numbered(16, 16).texture(), tiles = Tileset.fromTextureGrid(page, 8, 8), pictures = [for (drawnBefore in [false, true]) {
			var map = new TileMap(8, 8), root = new Sprite();
			map.addLayer("ground", tiles).setTile(0, 0, 0);
			map.textureSmoothing = TextureSmoothing.BILINEAR;
			root.addChild(map);
			root.scaleX = root.scaleY = 4;
			var before = drawnBefore ? rig.draw(root, 32, 32) : null;
			change(map);
			var seen = rig.draw(root, 32, 32);
			if (drawnBefore) Assert.notNull(PageAudit.unlike(seen, before), "It looks as before");
			root.dispose();
			seen;
		}];
		Assert.isNull(PageAudit.unlike(pictures[1], pictures[0]), "It looks otherwise than a map that wasn't drawn before");
		tiles.dispose();
		page.dispose();
		rig.dispose();
	}
}
