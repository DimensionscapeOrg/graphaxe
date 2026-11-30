package cases.rendering;

import gx._internal.lime.rendering.GLRenderContext;
import gx.display.BlendMode;
import gx.display.DisplayObject;
import gx.display.Image;
import gx.display.Quad;
import gx.display.Sprite;
import gx.display.TileMap;
import gx.display.TileMapRenderMode;
import gx.math.Matrix;
import gx.rendering.BatchEndReason;
import gx.rendering.Painter;
import gx.rendering.ShaderMaterial;
import gx.textures.Texture;
import gx.textures.TextureArrayFamily;
import gx.textures.TextureSmoothing;
import gx.textures.Tileset;
import lime.graphics.opengl.GL;
import support.PictureFixture;
import utest.Assert;
import utest.Test;

/** A tile map shares draws with what is round it, unless it is very large, and looks the same either way. */
@:access(lime.graphics.opengl.GL)
class TileMapSharingWebGlTest extends Test {
	#if (js && html5)
	static inline final SIZE = 48;

	var previous:lime.graphics.WebGLRenderContext;
	var context:Null<GLRenderContext>;
	var painter:Painter;
	var pictures:Array<Texture>;
	var seed = 1;

	public function setup():Void {
		previous = GL.context;
		context = null;
		pictures = [];
		var canvas = js.Browser.document.createCanvasElement();
		canvas.width = canvas.height = SIZE;
		var native:Dynamic = canvas.getContext("webgl2");
		if (native == null) return;
		GL.context = cast native;
		context = new GLRenderContext();
		painter = new Painter();
		pictures = [for (i in 0...4) PictureFixture.numbered(4, 4, null, i + 1).texture()];
	}

	public function teardown():Void {
		for (picture in pictures) picture.dispose();
		if (context != null) context.dispose();
		GL.context = previous;
	}

	public function testAMapSharesDrawsUntilADrawIsFull():Void {
		if (!drawable()) return;
		// Twice as wide as the screen, so that half of each layer is out of view: 48 by 48 tiles are in it, seven times
		var map = filled(96, 7), scene = between(map);
		Assert.equals(TileMapRenderMode.AUTO, map.renderMode);
		Assert.equals("frame_end 1", ends(scene));
		Assert.equals(7 * SIZE * SIZE + 2, painter.stats.quads);
		// An eighth is more than a draw holds, so each of its three by three chunks is a draw now
		var eighth = map.addLayer("eighth", map.getLayer("layer0").tileset);
		eighth.fillRect(0, 0, SIZE, SIZE, 1);
		Assert.equals("tile_map 73, frame_end 1", ends(scene));
		eighth.visible = false;
		Assert.equals("frame_end 1", ends(scene));
		eighth.visible = true;
		map.renderMode = TileMapRenderMode.SHARED;
		Assert.equals("frame_end 1, vertex_capacity 1", ends(scene));
		eighth.visible = false;
		map.renderMode = TileMapRenderMode.DIRECT;
		Assert.equals("tile_map 64, frame_end 1", ends(scene));
		// With nothing of it in view it is in nobody's way
		map.x = SIZE;
		Assert.equals("frame_end 1", ends(scene));
		scene.dispose();
	}

	public function testAViewCountsItsOwnLayers():Void {
		if (!drawable()) return;
		var map = filled(SIZE, 8), whole = between(map.createView()), some = between(map.createView(0, 2));
		Assert.equals(8 * 9 + 1, count(whole));
		Assert.equals(0, count(some));
		map.renderMode = TileMapRenderMode.DIRECT;
		Assert.equals(3 * 9 + 1, count(some));
		map.renderMode = TileMapRenderMode.SHARED;
		Assert.equals(0, count(whole));
		var own = between(map.createView(0, 2, TileMapRenderMode.DIRECT));
		Assert.equals(3 * 9 + 1, count(own));
		for (scene in [whole, some, own]) scene.dispose();
		map.dispose();
	}

	/** A chunk of more tiles than a draw holds takes several, and every one of its tiles is there, the last too. */
	public function testAChunkOfMoreTilesThanADrawHolds():Void {
		if (!drawable()) return;
		var family = new TextureArrayFamily("large");
		for (i in 0...2) family.addTexture(pictures[2 + i], i);
		for (size in [[128, 128, 2], [127, 129, 1], [200, 170, 3]]) for (first in [0, 2]) {
			function made(chunkWidth:Int, chunkHeight:Int, mode:TileMapRenderMode):Sprite {
				var tiles = new Tileset(), map = new TileMap(1, 1, chunkWidth, chunkHeight), scene = new Sprite();
				tiles.addTile(0, pictures[first]);
				// The last tile is of a picture that the first draw may have no room for
				tiles.addTile(1, pictures[first + 1]);
				var layer = map.addLayer("layer", tiles);
				seed = 5;
				for (y in 0...size[1]) for (x in 0...size[0]) layer.setTile(x, y, x == size[0] - 1 && y == size[1] - 1 ? 1 : 0, 0, 0x404040 + below(0xBFBFBF));
				// Its lower right corner fills the screen
				map.x = SIZE - size[0];
				map.y = SIZE - size[1];
				map.renderMode = mode;
				scene.addChild(map);
				return scene;
			}
			var small = made(16, 16, TileMapRenderMode.DIRECT), expected = PictureFixture.drawn(painter, context, small, SIZE, SIZE);
			small.dispose();
			for (mode in [TileMapRenderMode.SHARED, TileMapRenderMode.DIRECT]) {
				var large = made(size[0], size[1], mode);
				Assert.equals(expected, PictureFixture.drawn(painter, context, large, SIZE, SIZE), '$size, from $first, $mode');
				if (mode == TileMapRenderMode.SHARED) Assert.equals(size[2], painter.stats.drawCalls, '$size, from $first');
				large.dispose();
			}
		}
		Assert.equals(GL.NO_ERROR, GL.getError());
		family.dispose();
	}

	/** Maps of every kind among sprites, made at random. */
	public function testMapsLookTheSameEitherWay():Void {
		if (!drawable()) return;
		var fewer = 0, blank = 0;
		for (round in 0...120) {
			seed = round * 7919 + 1;
			var family = below(4) == 0 ? new TextureArrayFamily("tiles" + round) : null;
			if (family != null) for (i in 0...3) family.addTexture(pictures[i], i);
			var scene = new Sprite(), holder = new Sprite(), map = random();
			scene.addChild(sprite());
			scene.addChild(holder);
			holder.addChild(map);
			if (below(4) == 0) holder.rotationY = between01();
			if (below(3) == 0) {
				var view = map.createView(0, 0);
				view.x = between01() * 10;
				scene.addChild(view);
			}
			scene.addChild(sprite());
			map.renderMode = TileMapRenderMode.DIRECT;
			var expected = PictureFixture.drawn(painter, context, scene, SIZE, SIZE), draws = painter.stats.drawCalls;
			if (expected.split(expected.substr(0, 8)).length > SIZE * SIZE - 40) blank++;
			for (mode in [TileMapRenderMode.SHARED, TileMapRenderMode.AUTO]) {
				map.renderMode = mode;
				Assert.equals(expected, PictureFixture.drawn(painter, context, scene, SIZE, SIZE), 'scene $round, $mode');
			}
			if (painter.stats.drawCalls < draws) fewer++;
			scene.dispose();
			if (family != null) family.dispose();
		}
		Assert.isTrue(fewer > 80, 'Only $fewer took fewer draws');
		Assert.isTrue(blank < 20, '$blank showed next to nothing');
		Assert.equals(GL.NO_ERROR, GL.getError());
	}

	function random():TileMap {
		var map = new TileMap(4 + below(4), 4 + below(4), 1 + below(6), 1 + below(6));
		map.textureSmoothing = below(2) == 0 ? TextureSmoothing.NONE : TextureSmoothing.BILINEAR;
		for (l in 0...1 + below(3)) {
			var tiles = new Tileset();
			for (id in 0...3) tiles.addTile(id, pictures[below(4)]);
			var layer = map.addLayer("layer" + l, tiles);
			for (y in 0...8) for (x in 0...8) if (below(4) > 0)
				layer.setTile(x, y, below(3), below(8), below(2) == 0 ? 0xFFFFFF : below(0xFFFFFF), below(3) == 0 ? between01() : 1);
			if (below(3) == 0) layer.tint = below(0xFFFFFF);
			if (below(3) == 0) layer.alpha = between01();
			if (below(3) == 0) layer.offsetX = between01() * 9 - 4;
			if (below(3) == 0) layer.parallaxX = between01();
			if (below(5) == 0) layer.shaderMaterial = new ShaderMaterial();
		}
		map.scrollX = below(12);
		map.x = between01() * 16 - 4;
		map.y = between01() * 16 - 4;
		if (below(4) == 0) map.rotation = between01();
		if (below(4) == 0) map.scaleX = 0.5 + between01();
		if (below(4) == 0) map.alpha = between01();
		if (below(5) == 0) map.blendMode = BlendMode.ADD;
		return map;
	}

	function sprite():DisplayObject {
		var made:DisplayObject = below(2) == 0 ? new Image(pictures[below(4)]) : new Quad(20, 20, below(0xFFFFFF));
		made.x = below(30);
		made.y = below(30);
		made.scaleX = made.scaleY = 1 + below(3);
		return made;
	}

	/** Tiles of a pixel a side, `width` by 48 of them on each layer, in chunks of 16. */
	function filled(width:Int, layers:Int):TileMap {
		var tiles = new Tileset(), map = new TileMap(1, 1, 16, 16);
		tiles.addTile(1, pictures[0]);
		for (l in 0...layers) map.addLayer("layer" + l, tiles).fillRect(0, 0, width, SIZE, 1);
		return map;
	}

	function between(middle:DisplayObject):Sprite {
		var scene = new Sprite();
		scene.addChild(new Image(pictures[0]));
		scene.addChild(middle);
		scene.addChild(new Image(pictures[1]));
		return scene;
	}

	function ends(scene:Sprite):String {
		painter.renderToTarget(scene, context, null, SIZE, SIZE, new Matrix(), 1, 0, 1, true);
		Assert.equals(painter.stats.drawCalls, painter.stats.batchEnds.total);
		return painter.stats.batchEnds.toString();
	}

	function count(scene:Sprite):Int {
		ends(scene);
		return painter.stats.batchEnds.count(BatchEndReason.TILE_MAP);
	}

	function drawable():Bool {
		if (context == null) Assert.pass();
		return context != null;
	}

	inline function below(n:Int):Int {
		seed = (seed * 1103515245 + 12345) & 0x7FFFFFFF;
		return (seed >> 8) % n;
	}

	inline function between01():Float return below(1000) / 1000;
	#end
}
