package cases.rendering;

import gx.display.DisplayObject;
import gx.display.Quad;
import gx.display.Sprite;
import gx.display.TileFlags;
import gx.display.TileMap;
import gx.display.TileMapLayer;
import gx.display.TileMapRenderMode;
import gx.math.Rectangle;
import gx.textures.Texture;
import gx.textures.TextureSmoothing;
import gx.textures.TextureTree;
import gx.textures.TextureTreeOptions;
import gx.textures.Tileset;
import support.GlRig;
import support.HandDrawn;
import support.Lot;
import support.PageAudit;
import support.PictureFixture;
import utest.Assert;
import utest.Test;

/**
 * Tile maps against pictures worked out by hand, while tiles, layers, art and the view of them change, in every mode, whole
 * and in views; and what they answer about themselves against the same notes.
 */
class TileMapPixelsWebGlTest extends Test {
	static inline final SIZE = 48;
	/** Animations change with the clock. These are so slow, and begun so exactly, that they stand still while a test runs. **/
	static inline final FPS = 0.001;

	var rig:GlRig;
	var lot:Lot;
	var tree:TextureTree;
	var arts:Array<PictureFixture>;
	var tiles:Tileset;
	var map:TileMap;
	var notes:Array<LayerNotes>;
	var width:Int;
	var height:Int;
	var started:Float;

	public function testWhateverChanges():Void {
		for (api in ["webgl2", "webgl"]) {
			rig = GlRig.open(0, api, SIZE);
			if (rig == null) {
				Assert.pass();
				continue;
			}
			for (round in 0...40) {
				lot = new Lot(round + 1);
				// In an array, on pages, and by themselves; tiles as wide as high, and not
				begin(round % 3, round % 2 == 0 ? 6 : 8, round % 2 == 0 ? 6 : 4);
				for (step in 0...10) {
					for (_ in 0...1 + lot.below(8)) change();
					if (!looksRight('$api, round $round, step $step')) break;
					answers('round $round, step $step');
				}
				end();
			}
			Assert.equals(0, rig.error());
			rig.dispose();
		}
	}

	/** An animation goes on by itself with the clock, frame after frame in its order. One that is played once: `TilesPlayedOnceWebGlTest`. */
	public function testAnimationsGoOn():Void {
		rig = GlRig.open(0, "webgl2", SIZE);
		if (rig == null) {
			Assert.pass();
			return;
		}
		lot = new Lot(1);
		begin(0, 6, 6);
		var layer = map.addLayer("a", tiles), frames = [], from = haxe.Timer.stamp(), fits = [0, 1, 2];
		tiles.addAnimation(50, [0, 1, 2], 40);
		layer.setTile(0, 0, 0);
		layer.setAnimationOverride(0, 0, 50);
		// On a busy PC two looks can be many frames apart: then it takes longer to see them all
		while (haxe.Timer.stamp() - from < 0.4 || frames.length < 3 && haxe.Timer.stamp() - from < 10) {
			var before = (haxe.Timer.stamp() - from) * 40, seen = rig.draw(map, 6, 6), after = (haxe.Timer.stamp() - from) * 40;
			var which = [for (i in 0...3) if (PageAudit.unlike(seen, tile(i), 1) == null) i];
			Assert.equals(1, which.length, "it shows none of its frames");
			if (!frames.contains(which[0])) frames.push(which[0]);
			// Which frame it began at isn't told, only that it is so many further on
			fits = [for (first in fits) if ([for (at in Math.floor(before)...Math.floor(after) + 2) (at + first) % 3].contains(which[0])) first];
		}
		Assert.equals(3, frames.length);
		Assert.isTrue(fits.length > 0, "it doesn't keep time");
		end();
		rig.dispose();
	}

	/** Art of a tree that is changed, moved or taken away shows in the map without anything being told. */
	public function testArtThatMoves():Void {
		rig = GlRig.open(0, "webgl2", SIZE);
		if (rig == null) {
			Assert.pass();
			return;
		}
		for (mode in [TileMapRenderMode.DIRECT, TileMapRenderMode.SHARED]) {
			lot = new Lot(4);
			begin(1, 6, 6);
			map.renderMode = mode;
			var layer = map.addLayer("a", tiles);
			notes = [new LayerNotes(layer)];
			for (y in 0...4) for (x in 0...6) put(notes[0], x, y, lot.below(6), 0, 0xFFFFFF, 1);
			Assert.isTrue(looksRight("before"));
			for (step in 0...12) {
				var which = lot.below(6), was = arts[which];
				switch (step % 3) {
					case 0:
						arts[which] = PictureFixture.numbered(was.width, was.height, null, 1 + lot.below(6));
						tree.updatePixels('t$which', was.width, was.height, arts[which].pixels, false);
					case 1:
						// Something else goes, and what is left is put together
						tree.addPixels("extra" + step, 20, 20, new PictureFixture(20, 20).pixels, false);
						tree.evict("extra" + step);
						if (step == 4) tree.compact();
					default:
						arts[which] = PictureFixture.numbered(18, 18, null, 1 + lot.below(6));
						tree.evict('t$which');
						tree.addPixels('t$which', 18, 18, arts[which].pixels, false);
				}
				if (!looksRight('step $step')) break;
			}
			end();
		}
		rig.dispose();
	}

	/** One tile that changes doesn't send the whole map again. */
	public function testAChangeSendsLittle():Void {
		rig = GlRig.open(0, "webgl2", SIZE);
		if (rig == null) {
			Assert.pass();
			return;
		}
		lot = new Lot(8);
		begin(0, 6, 6);
		map.addLayer("a", tiles).fillRect(-40, -40, 100, 100, 1);
		rig.draw(map, SIZE, SIZE);
		var first = rig.last;
		rig.draw(map, SIZE, SIZE);
		var still = rig.last.vertexBytes;
		Assert.isTrue(still <= first.vertexBytes / 4, '$still bytes of vertices of ${first.vertexBytes}, and nothing changed');
		// Eight by eight tiles are to be seen, in chunks of five by three: what is out of sight costs nothing
		Assert.isTrue(first.quads >= 64 && first.quads <= 15 * 15, '${first.quads} quads');
		#if (js && html5)
		for (i in 0...5) {
			map.getLayerAt(0).setTile(i, i, 2);
			rig.draw(map, SIZE, SIZE);

			if (GlRig.COUNTS) Assert.equals(0, rig.last.textureBytes);
			// A chunk or two, not the whole map
			if (GlRig.COUNTS) Assert.isTrue(rig.last.vertexBytes <= still + 15 * 4 * 32, '${rig.last.vertexBytes} bytes of vertices, and $still when nothing changes');
			Assert.equals(first.draws, rig.last.draws);
		}
		#end
		map.x = SIZE * 100;
		rig.draw(map, SIZE, SIZE);
		Assert.equals(0, rig.last.quads);
		end();
		rig.dispose();
	}

	function begin(home:Int, width:Int, height:Int):Void {
		this.width = width;
		this.height = height;
		started = haxe.Timer.stamp();
		// Each three times as large as a tile, as large, or, when it is square, a third
		arts = [for (i in 0...6) {
			var by = i % 3 == 0 ? 3 : 1;
			i == 4 && width == 6 ? PictureFixture.numbered(2, 2, null, i + 1) : PictureFixture.numbered(width * by, height * by, null, i + 1);
		}];
		tree = new TextureTree(null, new TextureTreeOptions(64, 64, 1, 1, null, CPU, home == 0 ? ADVANCED : STANDARD), rig.runtime);
		tiles = new Tileset();
		if (home < 2) {
			for (i => art in arts) tree.addPixels('t$i', art.width, art.height, art.pixels, false);
			tiles.bindTextureTreeEntries(tree, [for (i in 0...arts.length) 't$i']);
		} else {
			singles = [for (art in arts) art.texture()];
			for (i => one in singles) tiles.addTile(i, one);
		}
		for (id in 0...2) tiles.addAnimation(60 + id, [id, id + 2, id + 1, 5], FPS, id == 0);
		// Chunks of odd sizes, so that they end where nothing else does
		map = new TileMap(width, height, 5, 3);
		map.textureSmoothing = TextureSmoothing.NONE;
		notes = [];
	}

	var singles:Array<Texture> = [];

	function end():Void {
		map.dispose();
		tiles.dispose();
		tree.dispose();
		for (one in singles) one.dispose();
		singles = [];
	}

	function change():Void {
		if (notes.length == 0 || notes.length < 4 && lot.chance(6)) {
			notes.push(new LayerNotes(map.addLayer("layer" + lot.below(1000000), tiles)));
			return;
		}
		var one = lot.pick(notes), layer = one.layer, x = lot.below(14) - 4, y = lot.below(16) - 4;
		switch (lot.below(14)) {
			case 0 | 1 | 2: put(one, x, y, lot.below(6), flags(), tint(), alpha());
			case 3 | 4:
				var across = 1 + lot.below(9), down = 1 + lot.below(9), id = lot.below(6), flags = flags(), tint = tint(), alpha = alpha();
				for (row in y...y + down) for (column in x...x + across) layer.clearAnimationOverride(column, row);
				layer.fillRect(x, y, across, down, id, flags, tint, alpha);
				for (row in y...y + down) for (column in x...x + across) one.note(column, row, id, flags, tint, alpha);
			case 5:
				layer.clearRect(x, y, 3, 2);
				for (row in y...y + 2) for (column in x...x + 3) one.cells.remove('$column,$row');
			case 6:
				layer.beginEdit();
				layer.beginEdit();
				for (_ in 0...6) put(one, lot.below(9), lot.below(9), lot.below(7) - 1, flags(), tint(), 1);
				layer.endEdit();
				layer.endEdit();
			case 7 | 8:
				var cells = [for (cell in one.cells) cell];
				if (cells.length > 0) {
					cells.sort((a, b) -> a.y != b.y ? a.y - b.y : a.x - b.x);
					var cell = lot.pick(cells), speed = lot.pick([1.0, 2.0]);
					if (lot.chance(4)) {
						layer.clearAnimationOverride(cell.x, cell.y);
						cell.shown = cell.id;
					} else {
						// So that it is now in the middle of this frame of it
						var id = lot.below(2), at = lot.below(9) - 2, frames = [id, id + 2, id + 1, 5];
						layer.setAnimationOverride(cell.x, cell.y, 60 + id, (at + 0.5) / FPS / speed - started, speed);
						cell.shown = frames[id == 0 ? ((at % 4) + 4) % 4 : at < 0 ? 0 : at > 3 ? 3 : at];
					}
				}
			case 9:
				layer.offsetX = lot.below(9) - 4;
				layer.offsetY = lot.below(9) - 4;
				layer.parallaxX = lot.pick([1, 0, 0.5, 2]);
				layer.parallaxY = lot.pick([1, 0, 0.5, 2]);
			case 10:
				layer.alpha = lot.pick([1, 1, 0.5, 0]);
				layer.tint = tint();
			case 11: layer.visible = !lot.chance(3);
			case 12:
				map.scrollX = 2 * lot.below(12) - 6;
				map.scrollY = 2 * lot.below(12) - 6;
			default:
				if (lot.chance(4)) {
					map.removeLayer(layer);
					notes.remove(one);
				} else {
					map.x = lot.below(12) - 4;
					map.y = lot.below(12) - 4;
					map.scaleX = 1 + lot.below(2);
					map.scaleY = 1 + lot.below(2);
				}
		}
	}

	function put(one:LayerNotes, x:Int, y:Int, id:Int, flags:Int, tint:Int, alpha:Float):Void {
		// Whether an animation given to a cell should outlive its tile isn't for this test to say
		one.layer.clearAnimationOverride(x, y);
		if (id < 0 && lot.chance(2)) one.layer.clearTile(x, y) else one.layer.setTile(x, y, id, flags, tint, alpha);
		one.note(x, y, id, flags, tint, alpha);
	}

	function flags():Int {
		if (lot.chance(2)) return 0;
		// A quarter turn of what isn't square would fall between pixels
		return lot.pick(width == height ? [TileFlags.NONE, TileFlags.ROTATE_90, TileFlags.ROTATE_180, TileFlags.ROTATE_270] : [TileFlags.NONE, TileFlags.ROTATE_180])
			| lot.pick([TileFlags.NONE, TileFlags.FLIP_X, TileFlags.FLIP_Y, 3]);
	}

	function tint():Int return lot.chance(2) ? 0xFFFFFF : lot.below(0x1000000);

	function alpha():Float return lot.chance(2) ? 1 : 0.5;

	/** The map between two other things, in each mode, and as views of its lower and upper layers. **/
	function looksRight(said:String):Bool {
		var hand = new HandDrawn(SIZE, SIZE, 0x203040);
		hand.rect(2, 2, 20, 20, (_, _) -> 0xFFFFFFFF, 0x808000, 1, NORMAL);
		for (one in notes) handLayer(hand, one);
		hand.rect(20, 20, 20, 20, (_, _) -> 0xFFFFFFFF, 0x800080, 0.5, NORMAL);
		for (way in 0...5) {
			var nodes:Array<DisplayObject> = [map], scene = new Sprite(), modes = [TileMapRenderMode.DIRECT, TileMapRenderMode.SHARED, TileMapRenderMode.AUTO];
			if (way < 3) map.renderMode = modes[way]
			else {
				var split = lot.below(notes.length + 1) - 1, mode = modes[way - 2];
				nodes = split < 0 ? [map.createView(0, -1, mode)] : [map.createView(0, split, mode)];
				if (split >= 0 && split < notes.length - 1) nodes.push(map.createView(split + 1, -1, mode));
				for (node in nodes) {
					node.x = map.x;
					node.y = map.y;
					node.scaleX = map.scaleX;
					node.scaleY = map.scaleY;
				}
			}
			scene.addChild(quad(2, 0x808000, 1));
			for (node in nodes) scene.addChild(node);
			scene.addChild(quad(20, 0x800080, 0.5));
			var wrong = PageAudit.unlike(rig.draw(scene, SIZE, SIZE, 0x203040), hand.picture, 6);
			Assert.isNull(wrong, '$said, way $way: $wrong');
			map.removeFromParent();
			scene.dispose();
			if (wrong != null) return false;
		}
		return true;
	}

	function handLayer(hand:HandDrawn, one:LayerNotes):Void {
		if (!one.layer.visible) return;
		var left = movedX(one.layer), top = movedY(one.layer), across = Std.int(map.scaleX), down = Std.int(map.scaleY);
		for (cell in one.cells) {
			var art = PageAudit.argb(arts[cell.shown]), color = 0;
			for (shift in [0, 8, 16]) color |= Math.round(((cell.tint >> shift) & 255) * ((one.layer.tint >> shift) & 255) / 255) << shift;
			hand.rect(Std.int(map.x + (cell.x * width + left) * across), Std.int(map.y + (cell.y * height + top) * down), width * across, height * down, (px, py) -> {
				var u = (px + 0.5) / (width * across), v = (py + 0.5) / (height * down);
				// Undone from the last to the first
				if (cell.flags & TileFlags.FLIP_Y != 0) v = 1 - v;
				if (cell.flags & TileFlags.FLIP_X != 0) u = 1 - u;
				var x = u, y = v;
				if (cell.flags & TileFlags.ROTATE_90 != 0) {
					x = v;
					y = 1 - u;
				} else if (cell.flags & TileFlags.ROTATE_180 != 0) {
					x = 1 - u;
					y = 1 - v;
				} else if (cell.flags & TileFlags.ROTATE_270 != 0) {
					x = 1 - v;
					y = u;
				}
				return art.get(Std.int(x * art.width), Std.int(y * art.height));
			}, color, cell.alpha * one.layer.alpha, NORMAL);
		}
	}

	/** What it says about where things are. **/
	function answers(said:String):Void {
		var bounds:Rectangle = null;
		for (one in notes) {
			for (_ in 0...6) {
				var x = lot.below(24) - 8, y = lot.below(24) - 8, cell = one.cells['$x,$y'];
				if (one.layer.getTile(x, y) != (cell == null ? -1 : cell.id)) Assert.fail('$said: tile $x, $y');
			}
			if (one.layer.visible && one.layer.alpha > 0) for (cell in one.cells) {
				var at = new Rectangle(cell.x * width + movedX(one.layer), cell.y * height + movedY(one.layer), width, height);
				bounds = bounds == null ? at : bounds.union(at);
			}
		}
		if (bounds == null) bounds = new Rectangle();
		var told = map.getLocalBounds();
		Assert.isTrue(told.equals(bounds), '$said: it is $bounds and says $told');
		for (_ in 0...6) {
			var x = lot.below(80) - 20 + 0.5, y = lot.below(80) - 20 + 0.5, top:LayerNotes = null, tileX = 0, tileY = 0;
			for (one in notes) if (one.layer.visible && one.layer.alpha > 0) {
				var column = Math.floor((x - movedX(one.layer)) / width), row = Math.floor((y - movedY(one.layer)) / height);
				if (one.cells.exists('$column,$row')) {
					top = one;
					tileX = column;
					tileY = row;
				}
			}
			var hit = map.pickTileAtLocal(x, y);
			Assert.isTrue(top == null ? hit == null : hit != null && hit.layer == top.layer && hit.tileX == tileX && hit.tileY == tileY && hit.tileId == top.cells['$tileX,$tileY'].id,
				'$said: what is at $x, $y');
			var global = map.localToGlobal(x, y), other = map.pickTileAtGlobal(global.x, global.y);
			Assert.isTrue(top == null ? other == null : other != null && other.layer == top.layer && other.tileX == tileX, '$said: what is at $x, $y, seen from outside');
			if (top != null) Assert.isTrue(map.getTileBounds(tileX, tileY, top.layer).contains(x, y));
		}
	}

	function movedX(layer:TileMapLayer):Float return layer.offsetX - map.scrollX * layer.parallaxX;

	function movedY(layer:TileMapLayer):Float return layer.offsetY - map.scrollY * layer.parallaxY;

	/** The art of a tile at a tile's size, as it is seen. **/
	function tile(id:Int):PictureFixture {
		var art = PageAudit.argb(arts[id]), made = new PictureFixture(width, height);
		for (y in 0...height) for (x in 0...width) made.set(x, y, art.get(Std.int((x + 0.5) * art.width / width), Std.int((y + 0.5) * art.height / height)));
		return made;
	}

	static function quad(at:Int, color:Int, alpha:Float):Quad {
		var made = new Quad(20, 20, color);
		made.x = made.y = at;
		made.alpha = alpha;
		return made;
	}
}

private class LayerNotes {
	public final layer:TileMapLayer;
	public final cells = new Map<String, Cell>();

	public function new(layer:TileMapLayer) this.layer = layer;

	public function note(x:Int, y:Int, id:Int, flags:Int, tint:Int, alpha:Float):Void {
		if (id < 0) cells.remove('$x,$y') else {

			cells.set('$x,$y', {x: x, y: y, id: id, shown: id, flags: flags, tint: tint, alpha: alpha});
		}
	}
}

private typedef Cell = {
	final x:Int;
	final y:Int;
	final id:Int;
	/** The tile its animation is at. **/
	var shown:Int;
	final flags:Int;
	final tint:Int;
	final alpha:Float;
}
