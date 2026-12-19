package cases.display;

import gx.display.Sprite;
import gx.display.TileFlags;
import gx.display.TileMap;
import gx.display.TileMapHit;
import gx.display.TileMapLayer;
import gx.display.TileMapView;
import gx.math.Point;
import gx.math.Rectangle;
import gx.textures.Tileset;
import utest.Assert;
import utest.Test;

/** Which tile is where, on a map whose layers are moved and scroll at their own pace, against a list kept by the test. */
class TileMapPlacesTest extends Test {
	static inline final TILE_WIDTH = 5;
	static inline final TILE_HEIGHT = 7;

	var seed:Int;
	var map:TileMap;
	var layers:Array<Known>;

	function setup():Void {
		seed = 7;
		map = new TileMap(TILE_WIDTH, TILE_HEIGHT, 3, 2);
		layers = [];
		for (i in 0...3) add('layer $i');
	}

	function teardown():Void map.dispose();

	/** However it was changed, cell by cell, by areas or many at once, a map holds what was put there. */
	public function testAMapHoldsWhatWasPutThere():Void {
		for (step in 0...400) {
			var layer = layers[random(3)], batched = random(4) == 0;
			if (batched) layer.layer.beginEdit();
			for (_ in 0...(batched ? 5 : 1)) {
				var x = random(16) - 8, y = random(16) - 8, width = random(6) - 1, height = random(6) - 1, tile = random(5);
				switch (random(5)) {
					case 0: put(layer, x, y, 1, 1, tile, () -> layer.layer.setTile(x, y, tile));
					case 1: put(layer, x, y, 1, 1, -1, () -> layer.layer.clearTile(x, y));
					case 2: put(layer, x, y, width, height, tile, () -> layer.layer.fillRect(x, y, width, height, tile));
					case 3: put(layer, x, y, width, height, -1, () -> layer.layer.fillRect(x, y, width, height, -1));
					case _: put(layer, x, y, width, height, -1, () -> layer.layer.clearRect(x, y, width, height));
				}
			}
			if (batched) layer.layer.endEdit();
			for (known in layers) for (y in -9...12) for (x in -9...12) if (known.layer.getTile(x, y) != known.at(x, y)) {
				Assert.fail('Step $step, ${known.layer.name}, $x, $y: ${known.layer.getTile(x, y)} instead of ${known.at(x, y)}');
				return;
			}
			sameBounds('step $step');
		}
	}

	/** A view of far more than the map, as one shrunk to next to nothing has, goes through no more of it than there is. */
	@:access(gx.display.TileMap)
	@:access(gx.display.TileMapLayer)
	public function testAViewOfMoreThanTheMapGoesThroughTheMap():Void {
		scatter();
		for (reach in [200.0, 3000.0, 1e12, 1e300]) for (index in 0...3) {
			var chunks = layers[index].layer.chunks, first = chunks[0];
			var left = first.chunkX, right = left, top = first.chunkY, bottom = top;
			for (chunk in chunks) {
				left = chunk.chunkX < left ? chunk.chunkX : left;
				right = chunk.chunkX > right ? chunk.chunkX : right;
				top = chunk.chunkY < top ? chunk.chunkY : top;
				bottom = chunk.chunkY > bottom ? chunk.chunkY : bottom;
			}
			Assert.isTrue(map.fitsOneDraw(new Rectangle(-reach, -reach, 2 * reach, 2 * reach), index, index));
			Assert.same([left, top, right, bottom], [map.minChunkX, map.minChunkY, map.maxChunkX, map.maxChunkY]);

			// Beside the map there is none of it, however much is seen
			map.fitsOneDraw(new Rectangle(200, 200, reach, reach), index, index);
			Assert.isTrue(map.maxChunkX < map.minChunkX && map.maxChunkY < map.minChunkY);
		}
		layers[0].layer.clearRect(-100, -100, 200, 200);
		map.fitsOneDraw(new Rectangle(-200, -200, 400, 400), 0, 0);
		Assert.isTrue(map.maxChunkX < map.minChunkX);
	}

	/** What is under a point is the tile of the topmost layer that is seen and has one there. Views of the map say the same. */
	public function testWhatIsUnderAPoint():Void {
		scatter();
		var holder = new Sprite(), views = [map.createView(), new TileMapView(map, 1, 1)];
		holder.addChild(map);
		for (view in views) holder.addChild(view);
		holder.x = 11;
		holder.scaleX = 2;
		map.x = 3;
		map.scaleY = -1;
		views[0].y = 6;
		views[1].rotation = 0.5;
		for (step in 0...60) {
			if (step > 0) change();
			var x = random(120) - 60 + 0.25, y = random(140) - 70 + 0.25, top:Known = null;
			for (known in layers) if (known.seen() && known.at(cellX(known, x), cellY(known, y)) >= 0) top = known;
			var spots:Array<{name:String, get:Array<Float>->Array<Dynamic>}> = [spot("the map", map, map), spot("a view", views[0], views[0]), spot("another", views[1], views[1])];
			for (spot in spots) {
				var place = 'step $step, $x, $y, ${spot.name}';
				var found = spot.get([x, y]);
				var hits:Array<TileMapHit> = [found[0], found[1]], ids:Array<Int> = [found[2], found[3]];
				for (hit in hits) {
					if (top == null) Assert.isNull(hit, place);
					else if (hit == null) Assert.fail('$place: nothing');
					else {
						Assert.equals(top.layer, hit.layer, place);
						Assert.equals(cellX(top, x), hit.tileX, place);
						Assert.equals(cellY(top, y), hit.tileY, place);
						Assert.equals(top.at(hit.tileX, hit.tileY), hit.tileId, place);
					}
				}
				for (id in ids) Assert.equals(top == null ? -1 : top.at(cellX(top, x), cellY(top, y)), id, place);
				// Asked for one layer, it says what is on that, seen or not
				for (i in 0...3) {
					Assert.equals(layers[i].at(cellX(layers[i], x), cellY(layers[i], y)), found[4 + i], '$place, layer $i');
					Assert.equals(found[4 + i], found[7 + i], '$place, layer $i');
				}
			}
		}
		holder.dispose();
	}

	/** Where a cell is, and which cell a place is in, for the map, for a layer, and through a view, are each other's opposites. */
	public function testPlacesAndCells():Void {
		scatter();
		var holder = new Sprite(), view = map.createView();
		holder.addChild(map);
		holder.addChild(view);
		holder.scaleX = 2;
		holder.y = 9;
		map.x = view.x = 4;
		for (step in 0...40) {
			if (step > 0) change();
			for (known in [null].concat(layers)) {
				var layer = known == null ? null : known.layer, x = random(20) - 10, y = random(20) - 10, left = x * TILE_WIDTH + moveX(known), top = y * TILE_HEIGHT + moveY(known);
				var kept = new Point(), box = new Rectangle();
				for (bounds in [map.getTileBounds(x, y, layer), view.getTileBounds(x, y, layer), map.getTileBounds(x, y, layer, box), box]) {
					near(left, bounds.x);
					near(top, bounds.y);
					Assert.equals(TILE_WIDTH, bounds.width);
					Assert.equals(TILE_HEIGHT, bounds.height);
				}
				for (point in [map.tileToLocal(x, y, layer), view.tileToLocal(x, y, layer), map.tileToLocal(x, y, layer, kept), kept]) at(left, top, point);
				for (point in [map.tileToGlobal(x, y, layer), view.tileToGlobal(x, y, layer), view.tileToGlobal(x, y, layer, kept), kept]) at((left + 4) * 2, top + 9, point);
				var inX = left + 1.25, inY = top + 1.75;
				for (point in [map.localToTile(inX, inY, layer), view.localToTile(inX, inY, layer), map.localToTile(inX, inY, layer, true, kept), kept,
					map.globalToTile((inX + 4) * 2, inY + 9, layer), view.globalToTile((inX + 4) * 2, inY + 9, layer)]) at(x, y, point);
				for (point in [map.localToTile(inX, inY, layer, false), view.localToTile(inX, inY, layer, false), map.globalToTile((inX + 4) * 2, inY + 9, layer, false),
					view.globalToTile((inX + 4) * 2, inY + 9, layer, false)]) at(x + 0.25, y + 0.25, point);
			}
		}
		holder.dispose();
	}

	/** A map and its views are as large as the tiles that are seen on their layers, and are touched there. */
	public function testAViewIsAsLargeAsItsLayers():Void {
		scatter();
		sameBounds("at first");
		for (step in 0...60) {
			change();
			sameBounds('step $step');
		}
		// More than one step later than it was last asked
		var view = map.createView(0, 0);
		view.getLocalBounds();
		view.firstLayerIndex = 1;
		view.lastLayerIndex = 2;
		Assert.equals(1, view.firstLayerIndex);
		Assert.equals(2, view.lastLayerIndex);
		same(expected(1, 2), view.getLocalBounds(), "moved on");
		view.lastLayerIndex = 1;
		same(expected(1, 1), view.getLocalBounds(), "one less");
		view.dispose();
	}

	/** Layers go by name and by number, and one that is taken away is gone from the map and its views. */
	public function testLayersComeAndGo():Void {
		scatter();
		var other = new TileMap(4, 4), stranger = other.addLayer("stranger", new Tileset()), view = map.createView();
		for (i in 0...3) {
			Assert.equals(layers[i].layer, map.getLayer('layer $i'));
			Assert.equals(layers[i].layer, map.getLayerAt(i));
		}
		for (index in [-1, 3]) {
			Assert.isNull(map.getLayerAt(index));
			map.removeLayerAt(index);
		}
		map.removeLayer(null);
		map.removeLayer(stranger);
		Assert.equals(3, map.numLayers);
		Assert.isNull(map.getLayer("stranger"));
		view.getLocalBounds();
		map.removeLayer(layers[2].layer);
		layers.pop();
		Assert.equals(2, map.numLayers);
		Assert.isNull(map.getLayer("layer 2"));
		sameBounds("without the last");
		same(expected(0, 1), view.getLocalBounds(), "a view without the last");
		map.removeLayerAt(0);
		layers.shift();
		Assert.equals(layers[0].layer, map.getLayerAt(0));
		same(expected(0, 0), view.getLocalBounds(), "a view of one");
		// The name is free again
		add("layer 0");
		Assert.equals(layers[1].layer, map.getLayer("layer 0"));
		for (wrong in [() -> map.addLayer("layer 0", new Tileset())]) Assert.raises(() -> wrong(), gx.errors.LookupError);
		for (wrong in [() -> map.addLayer("", new Tileset()), () -> map.addLayer(null, new Tileset()), () -> map.addLayer("new", null)]) Assert.raises(() -> wrong(), gx.errors.ArgumentError);
		for (wrong in ([() -> {map.tileToLocal(0, 0, stranger);}, () -> {map.localToTile(0, 0, stranger);}, () -> {map.getTileBounds(0, 0, stranger);}] : Array<Void->Void>)) Assert.raises(wrong, gx.errors.StateError);
		Assert.equals(2, map.numLayers);
		other.dispose();
	}

	/** A map of no size can't be, nor a view of none. */
	public function testWhatCannotBe():Void {
		for (sizes in [[0, 4, 4, 4], [4, 0, 4, 4], [4, 4, 0, 4], [4, 4, 4, 0], [-1, 4, 4, 4]]) Assert.raises(() -> new TileMap(sizes[0], sizes[1], sizes[2], sizes[3]), gx.errors.ArgumentError);
		var small = new TileMap(1, 1, 1, 1);
		small.addLayer("one", new Tileset()).setTile(-3, 5, 0);
		same(new Rectangle(-3, 5, 1, 1), small.getLocalBounds(), "one tile");
		small.dispose();
		Assert.raises(() -> new TileMapView(null), gx.errors.ArgumentError);
	}

	/** Once its map is gone, a view is of nothing. */
	public function testAViewOfAMapThatIsGone():Void {
		scatter();
		var view = map.createView();
		Assert.isTrue(view.getLocalBounds().width > 0);
		map.dispose();
		Assert.isNull(view.source);
		same(new Rectangle(), view.getLocalBounds(), "gone");
		same(new Rectangle(), view.getTileBounds(1, 1), "a cell");
		Assert.isNull(view.pickTileAtLocal(1, 1));
		Assert.isNull(view.pickTileAtGlobal(1, 1));
		Assert.equals(-1, view.getTileAtLocal(1, 1));
		Assert.equals(-1, view.getTileAtGlobal(1, 1));
		for (point in [view.tileToLocal(1, 1), view.tileToGlobal(1, 1), view.localToTile(1, 1), view.globalToTile(1, 1), view.localToTile(1, 1, null, true, new Point(3, 3))]) at(0, 0, point);
		view.dispose();
		map = new TileMap(4, 4);
	}

	// -- What the tests are made with

	function add(name:String):Void layers.push(new Known(map.addLayer(name, new Tileset())));

	/** The same numbers every time. **/
	function random(below:Int):Int {
		seed = (seed * 1103515245 + 12345) & 0x7FFFFFFF;
		return (seed >> 12) % below;
	}

	function put(known:Known, x:Int, y:Int, width:Int, height:Int, tile:Int, how:Void->Void):Void {
		how();
		for (row in 0...(height < 0 ? 0 : height)) for (column in 0...(width < 0 ? 0 : width)) known.put(x + column, y + row, tile);
	}

	function scatter():Void for (known in layers) for (_ in 0...25) {
		var x = random(16) - 8, y = random(14) - 7, tile = random(4);
		put(known, x, y, 1, 1, tile, () -> known.layer.setTile(x, y, tile, TileFlags.FLIP_X));
	}

	/** One thing about the map or a layer. **/
	function change():Void {
		var layer = layers[random(3)].layer;
		switch (random(10)) {
			case 0: map.scrollX = random(40) - 20 + 0.5;
			case 1: map.scrollY = random(40) - 20 + 0.25;
			case 2: layer.offsetX = random(20) - 10 + 0.125;
			case 3: layer.offsetY = random(20) - 10;
			case 4: layer.parallaxX = random(5) * 0.5;
			case 5: layer.parallaxY = random(5) * 0.5;
			case 6: layer.visible = !layer.visible;
			case 7: layer.alpha = [0, 0.5, 1, -3, 7][random(5)];
			case 8: map.pixelSnapping = !map.pixelSnapping;
			case _: put(layers[random(3)], 9, 9, 1, 1, random(2) - 1, () -> {});
				for (known in layers) known.layer.setTile(9, 9, known.at(9, 9));
		}
		for (known in layers) Assert.isTrue(known.layer.alpha >= 0 && known.layer.alpha <= 1);
	}

	function moveX(known:Known):Float return snap(known == null ? -map.scrollX : known.layer.offsetX - map.scrollX * known.layer.parallaxX);

	function moveY(known:Known):Float return snap(known == null ? -map.scrollY : known.layer.offsetY - map.scrollY * known.layer.parallaxY);

	function snap(value:Float):Float return map.pixelSnapping ? Math.round(value) : value;

	function cellX(known:Known, x:Float):Int return Math.floor((x - moveX(known)) / TILE_WIDTH);

	function cellY(known:Known, y:Float):Int return Math.floor((y - moveY(known)) / TILE_HEIGHT);

	/** The hits, the ids and the ids by layer that `seer` gives for a place on it, asked for there and from outside. **/
	function spot(name:String, on:gx.display.DisplayObject, seer:Dynamic):{name:String, get:Array<Float>->Array<Dynamic>} return {
		name: name,
		get: place -> {
			var x = place[0], y = place[1], global = on.localToGlobal(x, y), old = new TileMapHit(null, 77, 77, 77);
			if (Std.isOfType(seer, TileMap)) {
				var map:TileMap = seer;
				([map.pickTileAtLocal(x, y), map.pickTileAtGlobal(global.x, global.y, old), map.getTileAtLocal(x, y), map.getTileAtGlobal(global.x, global.y)] : Array<Dynamic>)
					.concat([for (known in layers) map.getTileAtLocal(x, y, known.layer)]).concat([for (known in layers) map.getTileAtGlobal(global.x, global.y, known.layer)]);
			} else {
				var view:TileMapView = seer;
				([view.pickTileAtLocal(x, y), view.pickTileAtGlobal(global.x, global.y, old), view.getTileAtLocal(x, y), view.getTileAtGlobal(global.x, global.y)] : Array<Dynamic>)
					.concat([for (known in layers) view.getTileAtLocal(x, y, known.layer)]).concat([for (known in layers) view.getTileAtGlobal(global.x, global.y, known.layer)]);
			}
		}
	};

	/** Round every tile of the layers that are seen, or nothing. **/
	function expected(first:Int, last:Int):Rectangle {
		var left = Math.POSITIVE_INFINITY, top = Math.POSITIVE_INFINITY, right = Math.NEGATIVE_INFINITY, bottom = Math.NEGATIVE_INFINITY;
		for (i in first...last + 1) if (i < layers.length && layers[i].seen()) for (cell in layers[i].cells()) {
			var x = cell[0] * TILE_WIDTH + moveX(layers[i]), y = cell[1] * TILE_HEIGHT + moveY(layers[i]);
			left = Math.min(left, x);
			top = Math.min(top, y);
			right = Math.max(right, x + TILE_WIDTH);
			bottom = Math.max(bottom, y + TILE_HEIGHT);
		}
		return left > right ? new Rectangle() : new Rectangle(left, top, right - left, bottom - top);
	}

	function sameBounds(name:String):Void {
		var all = expected(0, 2);
		same(all, map.getLocalBounds(), name);
		near(all.width, map.getLocalBoundsWidth());
		near(all.height, map.getLocalBoundsHeight());
		for (place in [[all.x + 1, all.y + 1, 1], [all.x - 1, all.y + 1, 0], [all.x + 1, all.bottom + 1, 0]]) {
			var hit = place[2] == 1 && all.width > 0;
			// All at 0 has no width, and is touched at 0
			if (all.width > 0) Assert.equals(hit ? map : null, map.hitTest(place[0], place[1]), name);
		}
		for (range in [[0, -1, 0, 2], [0, 0, 0, 0], [1, 2, 1, 2], [-4, 1, 0, 1], [2, 9, 2, 2], [2, 1, 2, 1], [5, 9, 3, 2]]) {
			var view = map.createView(range[0], range[1]), should = expected(range[2], range[3]), bounds = view.getLocalBounds();
			same(should, bounds, '$name, view of ${range[0]} to ${range[1]}');
			near(should.width, view.getLocalBoundsWidth());
			near(should.height, view.getLocalBoundsHeight());
			if (should.width > 0) {
				Assert.equals(view, view.hitTest(should.x + 1, should.y + 1));
				Assert.isNull(view.hitTest(should.x - 1, should.y + 1));
				view.interactive = false;
				Assert.isNull(view.hitTest(should.x + 1, should.y + 1));
				view.interactive = true;
				view.visible = false;
				Assert.isNull(view.hitTest(should.x + 1, should.y + 1));
			}
			view.dispose();
		}
	}

	static function same(should:Rectangle, is:Rectangle, name:String):Void
		Assert.isTrue(Math.abs(should.x - is.x) + Math.abs(should.y - is.y) + Math.abs(should.width - is.width) + Math.abs(should.height - is.height) < 0.001, '$name: $is instead of $should');

	static function near(should:Float, is:Float, ?pos:haxe.PosInfos):Void Assert.isTrue(Math.abs(should - is) < 0.001, '$is instead of $should', pos);

	static function at(x:Float, y:Float, point:Point, ?pos:haxe.PosInfos):Void Assert.isTrue(Math.abs(x - point.x) + Math.abs(y - point.y) < 0.001, '${point.x}, ${point.y} instead of $x, $y', pos);
}

/** A layer, and the tiles that should be on it. */
private class Known {
	public final layer:TileMapLayer;

	final tiles:Map<String, Int> = [];

	public function new(layer:TileMapLayer) this.layer = layer;

	public function at(x:Int, y:Int):Int return tiles.exists('$x,$y') ? tiles['$x,$y'] : -1;

	public function put(x:Int, y:Int, tile:Int):Void if (tile < 0) tiles.remove('$x,$y') else tiles['$x,$y'] = tile;

	public function seen():Bool return layer.visible && layer.alpha > 0;

	public function cells():Array<Array<Int>> return [for (key in tiles.keys()) key.split(",").map(part -> Std.parseInt(part))];
}
