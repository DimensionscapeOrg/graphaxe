package faults;

import gx.display.TileMap;
import gx.display.TileMapLayer;
import gx.textures.TextureStream;
import gx.textures.TextureStreamOptions;
import gx.textures.Tileset;
import support.GlRig;
import support.PictureFixture;
import utest.Assert;
import utest.Test;

/** A map asks a stream for the pages in view. When those go out of view, or a layer or the tiles go, it should let go of them, and doesn't. */
class StreamFaults extends Test {
	var rig:Null<GlRig>;
	var stream:TextureStream;
	var tiles:Tileset;
	var map:TileMap;
	var ground:TileMapLayer;

	function setup():Void {
		rig = GlRig.open(0, "webgl2", 16);
		if (rig == null) return;
		stream = new TextureStream(null, new TextureStreamOptions(0, 0, MANUAL), rig.runtime);
		for (i in 0...2) stream.addTexture('page$i', PictureFixture.numbered(16, 16, i + 1).texture());
		tiles = new Tileset().bindTextureStreamPageGrid(stream, "page0", 8, 8, 0, 0, 0, 16, 16);
		map = new TileMap(8, 8, 2, 2);
		ground = map.addLayer("ground", tiles);
		ground.setTile(0, 0, 1);
		rig.runtime.stage.addChild(map);
		frames();
		asked([1, 0], "at first");
	}

	function teardown():Void {
		if (rig == null) return;
		map.dispose();
		tiles.dispose();
		stream.dispose();
		rig.dispose();
	}

	/** The stage gives every frame the same event, which the map takes for the same frame. */
	public function testOutOfView():Void {
		if (rig == null) return;
		tiles.bindTextureStreamPageGrid(stream, "page1", 8, 8, 0, 0, 4, 16, 16);
		ground.setTile(9, 0, 5);
		map.scrollX = 72;
		frames();
		asked([0, 1], "scrolled on");
		map.scrollX = 0;
		frames();
		asked([1, 0], "and back");
		ground.clearTile(0, 0);
		frames();
		asked([0, 0], "nothing there");
	}

	public function testUnseen():Void {
		if (rig == null) return;
		map.visible = false;
		frames();
		asked([0, 0], "not seen");
	}

	public function testALayerIsTakenAway():Void {
		if (rig == null) return;
		map.removeLayer(ground);
		frames();
		asked([0, 0], "without its layer");
	}

	public function testATileOfItsOwn():Void {
		if (rig == null) return;
		tiles.addTile(0, PictureFixture.numbered(8, 8).texture());
		frames();
		asked([0, 0], "the page isn't followed any more");
	}

	public function testAnotherPageInItsPlace():Void {
		if (rig == null) return;
		tiles.bindTextureStreamPageGrid(stream, "page1", 8, 8, 0, 0, 0, 16, 16);
		frames();
		asked([0, 1], "another page");
	}

	public function testTheTilesAreThrownAway():Void {
		if (rig == null) return;
		tiles.dispose();
		frames();
		asked([0, 0], "no tiles");
	}

	function frames():Void for (_ in 0...4) {
		rig.runtime.advanceTime(0.016);
		rig.runtime.render();
	}

	function asked(times:Array<Int>, when:String):Void {
		var are = [for (i in 0...2) stream.getEntry('page$i').requestCount];
		Assert.same(times, are, '$when: $are');
	}
}
