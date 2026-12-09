package cases.rendering;

import gx.display.DisplayObject;
import gx.display.Sprite;
import gx.display.TileMap;
import gx.display.TileMapRenderMode;
import gx.textures.TextureSmoothing;
import gx.textures.Tileset;
import support.GlRig;
import support.PageAudit;
import support.PictureFixture;
import utest.Assert;
import utest.Test;

/** How a map is smoothed, and the inset of its tiles, count from the next frame on, whether it was drawn before or not. */
class TileMapSamplingWebGlTest extends Test {
	public function testSmoothing():Void check(map -> map.textureSmoothing = TextureSmoothing.NONE);

	public function testInset():Void check(map -> map.subTextureInset = 0.5);

	public function testBothAndBack():Void check(map -> {
		map.textureSmoothing = TextureSmoothing.NONE;
		map.subTextureInset = 0.25;
	}, map -> {
		map.textureSmoothing = TextureSmoothing.BILINEAR;
		map.subTextureInset = 0;
	});

	/** What all are smoothed by that weren't told otherwise. */
	public function testTheOneForAll():Void {
		var before = TextureSmoothing.defaultTextureSmoothing;
		check(_ -> TextureSmoothing.defaultTextureSmoothing = TextureSmoothing.NONE, _ -> TextureSmoothing.defaultTextureSmoothing = TextureSmoothing.BILINEAR, false);
		TextureSmoothing.defaultTextureSmoothing = before;
	}

	/** Each change is seen in a map that was drawn before as in one that wasn't, drawn by itself or with others, and in a view of it. */
	function check(change:TileMap->Void, ?back:TileMap->Void, told:Bool = true):Void {
		var rig = GlRig.open(0, "webgl2", 32);
		if (rig == null) {
			Assert.pass();
			return;
		}
		var page = PictureFixture.numbered(16, 16).texture(), tiles = Tileset.fromTextureGrid(page, 8, 8);
		for (mode in [TileMapRenderMode.SHARED, TileMapRenderMode.DIRECT]) for (ofAView in [false, true]) {
			var pictures = [for (drawnBefore in [false, true]) {
				var map = new TileMap(8, 8), root = new Sprite(), node:DisplayObject = ofAView ? map.createView() : map;
				map.renderMode = mode;
				map.addLayer("ground", tiles).setTile(0, 0, 0);
				if (told) map.textureSmoothing = TextureSmoothing.BILINEAR;
				root.addChild(node);
				root.scaleX = root.scaleY = 4;
				if (back != null) back(map);
				var before = drawnBefore ? rig.draw(root, 32, 32) : null;
				change(map);
				var seen = rig.draw(root, 32, 32), name = '$mode, view: $ofAView';
				if (drawnBefore) {
					Assert.notNull(PageAudit.unlike(seen, before), '$name looks as before');
					if (back != null) {
						back(map);
						Assert.isNull(PageAudit.unlike(rig.draw(root, 32, 32), before), '$name isn\'t back');
					}
				}
				root.dispose();
				node.dispose();
				map.dispose();
				seen;
			}];
			Assert.isNull(PageAudit.unlike(pictures[1], pictures[0]), '$mode, view: $ofAView looks otherwise than a map that wasn\'t drawn before');
		}
		Assert.equals(0, rig.error());
		tiles.dispose();
		page.dispose();
		rig.dispose();
	}
}
