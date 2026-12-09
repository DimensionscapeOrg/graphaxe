package cases.rendering;

import gx.display.CacheMode;
import gx.display.DisplayObject;
import gx.display.Quad;
import gx.display.Sprite;
import gx.display.TileMap;
import gx.display.TileMapLayer;
import gx.textures.TextureStream;
import gx.textures.TextureStreamOptions;
import gx.textures.Tileset;
import support.GlRig;
import support.PictureFixture;
import utest.Assert;
import utest.Test;

/** A map asks a stream for the pages in view, and lets go of them once they are out of view, or a layer or the tiles go. What is still seen, of a frame that is shown again or a holder that is kept drawn, it keeps. */
class StreamedTilesGoWebGlTest extends Test {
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
		Assert.equals(0, rig.error());
		map.dispose();
		tiles.dispose();
		stream.dispose();
		rig.dispose();
	}

	public function testOutOfView():Void {
		if (none()) return;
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
		if (none()) return;
		map.visible = false;
		frames();
		asked([0, 0], "not seen");
	}

	public function testALayerIsTakenAway():Void {
		if (none()) return;
		map.removeLayer(ground);
		frames();
		asked([0, 0], "without its layer");
	}

	public function testATileOfItsOwn():Void {
		if (none()) return;
		tiles.addTile(0, PictureFixture.numbered(8, 8).texture());
		frames();
		asked([0, 0], "the page isn't followed any more");
	}

	public function testAnotherPageInItsPlace():Void {
		if (none()) return;
		tiles.bindTextureStreamPageGrid(stream, "page1", 8, 8, 0, 0, 0, 16, 16);
		frames();
		asked([0, 1], "another page");
	}

	public function testTheTilesAreThrownAway():Void {
		if (none()) return;
		tiles.dispose();
		frames();
		asked([0, 0], "no tiles");
	}

	/** A frame that is shown again draws nothing, nor does one that isn't drawn at all: what they show is still there. */
	public function testAStillPicture():Void {
		if (none()) return;
		rig.runtime.skipUnchangedFrames = true;
		frames();
		asked([1, 0], "shown again");
		for (_ in 0...4) rig.runtime.advanceTime(0.016);
		asked([1, 0], "not drawn");
		// And one drawing without it is enough
		map.visible = false;
		rig.runtime.advanceTime(0.016);
		rig.runtime.render();
		for (_ in 0...2) rig.runtime.advanceTime(0.016);
		asked([0, 0], "not seen");
	}

	/** A holder that is kept drawn shows the map without drawing it, for as long as the holder is seen. */
	public function testInAHolderThatIsKeptDrawn():Void {
		if (none()) return;
		var stage = map.parent, outer = new Sprite(), holder = new Sprite(), other = new Sprite();
		stage.addChild(outer);
		stage.addChild(other);
		outer.addChild(holder);
		var ways:Array<{name:String, keep:Void->Void, end:Void->Void}> = [
			{name: "kept drawn", keep: () -> outer.cacheMode = CacheMode.SOURCE, end: () -> outer.cacheMode = CacheMode.NONE},
			{name: "flattened", keep: () -> outer.flatten(), end: () -> outer.unflatten()}
		];
		for (way in ways) for (node in ([map, map.createView()] : Array<DisplayObject>)) {
			map.removeFromParent();
			holder.addChild(node);
			frames();
			way.keep();
			for (step in 0...6) {
				// Something else moves, so that the stage is drawn
				other.x = step;
				rig.runtime.advanceTime(0.016);
				rig.runtime.render();
			}
			asked([1, 0], way.name);
			outer.visible = false;
			frames();
			asked([0, 0], '${way.name}, not seen');
			outer.visible = true;
			way.end();
			frames();
			asked([1, 0], '${way.name} no more');
			node.removeFromParent();
			asked([0, 0], "taken away");
		}
	}

	/** As a mask it is needed for as long as what it masks is seen. */
	public function testAsAMask():Void {
		if (none()) return;
		var stage = map.parent, holder = new Sprite(), masked = new Quad(16, 16, 0xFF0000), other = new Sprite();
		stage.addChild(holder);
		stage.addChild(other);
		holder.addChild(masked);
		masked.mask = map;
		frames();
		asked([1, 0], "a mask");
		holder.cacheMode = CacheMode.SOURCE;
		for (step in 0...6) {
			other.x = step;
			rig.runtime.advanceTime(0.016);
			rig.runtime.render();
		}
		asked([1, 0], "of something kept drawn");
		holder.visible = false;
		frames();
		asked([0, 0], "of something not seen");
	}

	/** Two that show other parts each keep their own, and each lets go of its own. */
	public function testAViewSeesSomethingElse():Void {
		if (none()) return;
		tiles.bindTextureStreamPageGrid(stream, "page1", 8, 8, 0, 0, 4, 16, 16);
		ground.setTile(9, 0, 5);
		var view = map.createView(), stage = map.parent, holder = new Sprite();
		view.x = -72;
		stage.addChild(holder);
		holder.addChild(view);
		frames();
		asked([1, 1], "both");
		map.visible = false;
		frames();
		asked([0, 1], "the view alone");
		view.x = 0;
		frames();
		asked([1, 0], "which sees the other now");
		map.visible = true;
		frames();
		asked([1, 0], "both see it, and it is asked for once");
		holder.removeFromParent();
		frames();
		asked([1, 0], "the map alone");
		map.visible = false;
		frames();
		asked([0, 0], "neither");
		holder.dispose();
	}

	/** What an animation shows is there before its turn comes, and doesn't go in between. */
	public function testAnAnimationOverPages():Void {
		if (none()) return;
		tiles.bindTextureStreamPageGrid(stream, "page1", 8, 8, 0, 0, 4, 16, 16);
		tiles.addAnimation(9, [1, 4], 1000);
		ground.setAnimationOverride(0, 0, 9);
		frames();
		for (_ in 0...20) {
			asked([1, 1], "every frame of it");
			frames();
		}
		ground.clearAnimationOverride(0, 0);
		frames();
		asked([1, 0], "without it");
	}

	/** A page that is taken from the stream and put back, with no frame in between, is asked for as before. */
	public function testAPageIsPutBack():Void {
		if (none()) return;
		stream.remove("page0");
		frames();
		stream.addTexture("page0", PictureFixture.numbered(16, 16, 3).texture());
		frames();
		asked([1, 0], "after a while");
		stream.remove("page0");
		stream.addTexture("page0", PictureFixture.numbered(16, 16, 4).texture());
		frames();
		asked([1, 0], "at once");
		Assert.isTrue(stream.getEntry("page0").resident);
		// Somebody else's request is left alone
		stream.request("page0");
		map.visible = false;
		frames();
		asked([1, 0], "theirs");
		stream.release("page0");
	}

	function none():Bool {
		if (rig == null) Assert.pass();
		return rig == null;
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
