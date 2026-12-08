package cases.rendering;

import gx.display.Sprite;
import gx.display.TileMap;
import gx.display.TileMapLayer;
import gx.display.TileMapView;
import gx.textures.TextureStream;
import gx.textures.TextureStreamOptions;
import gx.textures.Tileset;
import support.GlRig;
import support.PictureFixture;
import utest.Assert;
import utest.Test;

/** A map asks a stream for the pages whose tiles are in view, once each, and lets go of them when it goes. That it doesn't when they go out of view is a known fault: `faults.StreamFaults`. */
class StreamedTilesWebGlTest extends Test {
	static inline final SIZE = 32;

	var rig:Null<GlRig>;
	var stream:TextureStream;
	var tiles:Tileset;
	var map:TileMap;
	var ground:TileMapLayer;

	function setup():Void {
		rig = GlRig.open(0, "webgl2", SIZE);
		if (rig == null) return;
		stream = new TextureStream(null, new TextureStreamOptions(0, 0, MANUAL), rig.runtime);
		tiles = new Tileset();
		for (i in 0...3) {
			stream.addTexture('page$i', PictureFixture.numbered(16, 16, i + 1).texture());
			tiles.bindTextureStreamPageGrid(stream, 'page$i', 8, 8, 0, 0, i * 4, 16, 16);
		}
		// Each page's tiles are on a screen of their own
		map = new TileMap(8, 8, 2, 2);
		ground = map.addLayer("ground", tiles);
		for (i in 0...3) ground.fillRect(i * 10, 0, 2, 2, i * 4 + 1);
		rig.runtime.stage.addChild(map);
	}

	function teardown():Void {
		if (rig == null) return;
		Assert.equals(0, rig.error());
		map.dispose();
		tiles.dispose();
		stream.dispose();
		rig.dispose();
	}

	/** As it scrolls, what comes into view is asked for and drawn. */
	public function testAsItScrolls():Void {
		if (none()) return;
		asked([0, 0, 0], "before it is drawn");
		for (screen in [0, 1, 2, 1, 0]) {
			map.scrollX = screen * 80;
			frames(3);
			shows([screen], 'on screen $screen');
			var page = PictureFixture.numbered(16, 16, screen + 1), seen = rig.drawStaged(map.parent, SIZE, SIZE);
			// The second tile of the page, on all four cells
			for (y in 0...16) for (x in 0...16) if (seen.get(x, y) != turned(page.get(8 + x % 8, y % 8))) {
				Assert.fail('Screen $screen, $x, $y: ${StringTools.hex(seen.get(x, y))} instead of ${StringTools.hex(turned(page.get(8 + x % 8, y % 8)))}');
				return;
			}
		}
		// Two at once
		map.scaleX = 0.25;
		frames(3);
		shows([0, 1], "from further away");
	}

	/** Cells that change, by themselves or because the tile does, ask for what they show now. */
	public function testAsItChanges():Void {
		if (none()) return;
		frames(3);
		asked([1, 0, 0], "at first");
		ground.setTile(0, 0, 4);
		frames(3);
		shows([0, 1], "one of another");
		ground.fillRect(0, 0, 2, 2, 8);
		frames(3);
		shows([2], "all of another");
	}

	/** A tile that is animated needs the page of the frame it shows. */
	public function testAnAnimation():Void {
		if (none()) return;
		ground.setTile(0, 0, 0);
		frames(3);
		asked([1, 0, 0], "without it");
		tiles.addAnimation(0, [4], 1);
		frames(3);
		shows([0, 1], "with it");
	}

	/** Every layer asks for itself, unless it is told not to. */
	public function testLayersAskForThemselves():Void {
		if (none()) return;
		var second = map.addLayer("second", tiles);
		second.setTile(0, 0, 0);
		second.setTile(1, 0, 4);
		frames(3);
		asked([2, 1, 0], "two layers");
		Assert.isTrue(second.streamResidencyEnabled);
		second.streamResidencyEnabled = false;
		asked([1, 0, 0], "told not to");
		frames(3);
		asked([1, 0, 0], "it doesn't");
		second.streamResidencyEnabled = true;
		frames(3);
		asked([2, 1, 0], "told to");
		second.tileset = new Tileset();
		asked([1, 0, 0], "with other tiles");
		frames(3);
		asked([1, 0, 0], "it still has none");
		second.tileset = tiles;
		frames(3);
		asked([2, 1, 0], "with these again");
	}

	/** A map that is taken away or thrown away lets go of everything, unless a view of it is still there. */
	public function testAMapGoes():Void {
		if (none()) return;
		var stage = map.parent;
		frames(3);
		asked([1, 0, 0], "at first");
		map.removeFromParent();
		asked([0, 0, 0], "taken away");
		stage.addChild(map);
		frames(3);
		asked([1, 0, 0], "back");
		var view = new TileMapView(map);
		stage.addChild(view);
		map.removeFromParent();
		frames(3);
		asked([1, 0, 0], "a view of it");
		view.removeFromParent();
		asked([0, 0, 0], "not even that");
		stage.addChild(map);
		frames(3);
		asked([1, 0, 0], "back once more");
		map.dispose();
		asked([0, 0, 0], "thrown away");
		map = new TileMap(4, 4);
	}

	// -- What the tests are made with

	function none():Bool {
		if (rig == null) Assert.pass();
		return rig == null;
	}

	function frames(count:Int):Void for (_ in 0...count) {
		rig.runtime.advanceTime(0.016);
		rig.runtime.render();
	}

	/** Each of these is asked for once. Whether others still are isn't looked at. **/
	function shows(pages:Array<Int>, when:String):Void for (page in pages) Assert.equals(1, stream.getEntry('page$page').requestCount, '$when, page $page');

	/** A picture made by hand has its red and blue the other way round. **/
	static function turned(color:Int):Int return (color & 0xFF00FF00) | ((color & 0xFF) << 16) | ((color >> 16) & 0xFF);

	/** How often each page is asked for at the moment. **/
	function asked(times:Array<Int>, when:String):Void {
		var are = [for (i in 0...3) stream.getEntry('page$i').requestCount];
		Assert.same(times, are, '$when: $are');
	}
}
