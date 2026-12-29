package cases.rendering;

import gx._internal.lime.rendering.GLRenderContext;
import gx.display.TileMap;
import gx.display.TileMapLayer;
import gx.events.Event;
import gx.rendering.Painter;
import gx.textures.Texture;
import gx.textures.TextureTree;
import gx.textures.TextureTreeOptions;
import gx.textures.Tileset;
import gx.textures.TilesetChange;
import lime.graphics.opengl.GL;
import support.PictureFixture;
import utest.Assert;
import utest.Test;

/** When a tileset changes, only the chunks that show what changed are made again. */
@:access(lime.graphics.opengl.GL)
@:access(gx.display.TileMapLayer)
@:access(gx.textures.TilesetChange)
class TileChunksWebGlTest extends Test {
	#if (js && html5)
	static inline final SIZE = 64;
	/** So slow that an animation stays at one frame. */
	static inline final SLOW = 0.000001;

	var previous:lime.graphics.WebGLRenderContext;
	var context:Null<GLRenderContext>;
	var painter:Painter;
	var pictures:Array<Texture>;
	var tree:TextureTree;
	var seed = 1;

	public function setup():Void {
		previous = GL.context;
		context = null;
		pictures = [];
		tree = null;
		var canvas = js.Browser.document.createCanvasElement();
		canvas.width = canvas.height = SIZE;
		var native:Dynamic = canvas.getContext("webgl2");
		if (native == null) return;
		GL.context = cast native;
		context = new GLRenderContext();
		painter = new Painter();
		pictures = [for (i in 0...12) PictureFixture.numbered(4, 4, null, i + 1).texture()];
	}

	public function teardown():Void {
		for (picture in pictures) picture.dispose();
		if (tree != null) tree.dispose();
		if (context != null) context.dispose();
		GL.context = previous;
	}

	public function testOnlyTheChunksThatShowItAreMadeAgain():Void {
		if (!drawable()) return;
		// 4 by 4 chunks of 4 by 4 tiles, each with a tile of its own: chunk 3 shows tile 3
		var tiles = new Tileset(), map = new TileMap(4, 4, 4, 4), layer = map.addLayer("ground", tiles);
		for (i in 0...6) tiles.addTile(i, pictures[i]);
		for (chunk in 0...16) layer.fillRect(chunk % 4 * 4, (chunk >> 2) * 4, 4, 4, chunk);
		drawn(map);
		Assert.equals("", madeAgain(layer));

		// Of a tile that had no picture yet, of one that has another now, and of one that nothing shows
		tiles.addTile(9, pictures[6]);
		Assert.equals("9", madeAgain(layer));
		drawn(map);
		tiles.addTile(3, pictures[7]);
		tiles.addTile(5, pictures[8]);
		Assert.equals("3 5", madeAgain(layer));
		drawn(map);
		tiles.addTile(40, pictures[9]);
		Assert.equals("", madeAgain(layer));

		// What an animation shows, when it comes and when one of its pictures does
		tiles.addAnimation(2, [2, 20, 21], SLOW);
		Assert.equals("2", madeAgain(layer));
		drawn(map);
		layer.setAnimationOverride(0, 0, 2);
		drawn(map);
		for (frame in [20, 21]) {
			tiles.addTile(frame, pictures[10]);
			Assert.equals("0 2", madeAgain(layer));
			drawn(map);
		}

		// Its layout may be about any tile
		tiles.setGridLayout(4, 4, 4, 4);
		Assert.equals([for (chunk in 0...16) chunk].join(" "), madeAgain(layer));
		drawn(map);
		layer.tileset = new Tileset();
		tiles.addTile(1, pictures[11]);
		drawn(map);
		Assert.equals("", madeAgain(layer));
		map.dispose();
	}

	/** Many at once, in rows that begin and end anywhere, and tiles far apart. */
	public function testRowsOfTilesThatChange():Void {
		if (!drawable()) return;
		var ends = [0, 1, 30, 31, 32, 33, 62, 63, 64, 65, 95, 96, 99, 127, 128, 200];
		var tiles = new Tileset(), map = new TileMap(4, 4, 4, 4), layer = map.addLayer("ground", tiles);
		for (chunk in 0...16) layer.fillRect(chunk % 4 * 4, (chunk >> 2) * 4, 4, 4, ends[chunk]);
		for (round in 0...200) {
			seed = round * 7919 + 1;
			drawn(map);
			var changed = new Map<Int, Bool>(), told = [];
			for (_ in 0...1 + random(3)) {
				var first = ends[random(16)], count = random(4) == 0 ? 1 + random(140) : 1 + random(3);
				for (tile in first...first + count) changed[tile] = true;
				told.push(first + "+" + count);
				tiles.dispatchEventWith(Event.CHANGE, false, new TilesetChange(tiles, first, count, false));
			}
			Assert.equals([for (tile in ends) if (changed.exists(tile)) tile].join(" "), madeAgain(layer), told.join(" "));
		}
		map.dispose();
	}

	/** A layer that isn't drawn, as in a room nobody looks into, has nothing made again: what it keeps of the changes stays small. */
	public function testWhatALayerThatIsNotDrawnKeeps():Void {
		if (!drawable()) return;
		var tiles = new Tileset(), map = new TileMap(4, 4, 4, 4), layer = map.addLayer("ground", tiles);
		layer.fillRect(0, 0, 4, 4, 99999);
		drawn(map);
		for (_ in 0...3) for (first in [99990, 5, 0]) tiles.dispatchEventWith(Event.CHANGE, false, new TilesetChange(tiles, first, 100000 - first, false));
		Assert.isTrue(layer.changedTiles.length <= 100000 / 32, layer.changedTiles.length + " numbers for 100000 tiles");
		Assert.equals("99999", madeAgain(layer));
		Assert.equals(0, layer.changedTiles.length);
		map.dispose();
	}

	public function testAnEntryOfATreeThatArrives():Void {
		if (!drawable()) return;
		tree = new TextureTree(null, new TextureTreeOptions(64, 64));
		var tiles = Tileset.fromTextureTreeEntries(tree, [for (i in 0...16) "tile" + i], 0), told = [];
		tiles.addEventListener(Event.CHANGE, event -> {
			var change:TilesetChange = event.data;
			told.push(change.firstTileId + "+" + change.tileCount);
		});
		var map = new TileMap(4, 4, 4, 4), layer = map.addLayer("ground", tiles);
		for (chunk in 0...16) layer.fillRect(chunk % 4 * 4, (chunk >> 2) * 4, 4, 4, chunk);
		drawn(map);
		tree.addPixels("tile6", 4, 4, PictureFixture.numbered(4, 4, null, 3).pixels, false);
		Assert.equals("6+1", told.join(" "));
		Assert.equals("6", madeAgain(layer));
		drawn(map);
		// A tile of its own in its place: the others don't follow the tree any more, which concerns whoever shows them
		tiles.addTile(2, pictures[0]);
		Assert.equals("6+1 0+16", told.join(" "));
		map.dispose();
	}

	/** Whatever changes, it looks as it does when every chunk is made again. */
	public function testItLooksAsWhenAllAreMadeAgain():Void {
		if (!drawable()) return;
		for (round in 0...12) {
			seed = round * 7919 + 1;
			var tiles = new Tileset(), map = new TileMap(4, 4, 4, 4), layers = [for (i in 0...2) map.addLayer("layer" + i, tiles)], kept = 0;
			for (step in 0...40) {
				for (_ in 0...1 + random(3)) switch (random(6)) {
					case 0 | 1: tiles.addTile(random(24), pictures[random(pictures.length)]);
					case 2: tiles.addAnimation(random(24), [for (_ in 0...1 + random(3)) random(24)], SLOW);
					case 3: layers[random(2)].setTile(random(16), random(16), random(25) - 1);
					case 4: layers[random(2)].setAnimationOverride(random(16), random(16), random(24));
					default: layers[random(2)].fillRect(random(16), random(16), 1 + random(4), 1 + random(4), random(24));
				}
				var seen = PictureFixture.drawn(painter, context, map, SIZE, SIZE);
				for (layer in layers) for (chunk in layer.chunks) {
					if (!chunk.dirty) kept++;
					chunk.dirty = true;
				}
				if (seen != PictureFixture.drawn(painter, context, map, SIZE, SIZE)) Assert.fail('round $round, step $step');
			}
			Assert.isTrue(kept > 0);
			map.dispose();
		}
	}

	function drawable():Bool {
		if (context == null) Assert.pass();
		return context != null;
	}

	function drawn(map:TileMap):Void PictureFixture.drawn(painter, context, map, SIZE, SIZE);

	/** The chunks that will be made again when the map is next drawn, each by the tile it is filled with. */
	function madeAgain(layer:TileMapLayer):String {
		layer.__followTileset();
		var tiles = [for (chunk in layer.chunks) if (chunk.dirty) chunk.tileIds[5]];
		tiles.sort((a, b) -> a - b);
		return tiles.join(" ");
	}

	function random(below:Int):Int {
		seed = (seed * 1103 + 12345) & 0xFFFFFF;
		return (seed >> 7) % below;
	}
	#end
}
