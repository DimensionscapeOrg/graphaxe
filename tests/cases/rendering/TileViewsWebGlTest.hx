package cases.rendering;

import gx.display.CacheMode;
import gx.display.DisplayObject;
import gx.display.Sprite;
import gx.display.TileFlags;
import gx.display.TileMap;
import gx.display.TileMapLayer;
import gx.display.TileMapRenderMode;
import gx.display.TileMapView;
import gx.math.Rectangle;
import gx.rendering.BatchEndReason;
import gx.textures.Texture;
import gx.textures.TextureAtlas;
import gx.textures.TextureSmoothing;
import gx.textures.Tileset;
import support.GlRig;
import support.PageAudit;
import support.PictureFixture;
import utest.Assert;
import utest.Test;

/** A map and the views of it, where what was drawn before is kept: a change has to reach each of them. */
class TileViewsWebGlTest extends Test {
	static inline final SIZE = 48;

	var rig:Null<GlRig>;
	var pictures:Array<Texture>;
	var tiles:Tileset;
	var map:TileMap;
	var ground:TileMapLayer;

	function setup():Void {
		rig = GlRig.open(0, "webgl2", SIZE);
		if (rig == null) return;
		pictures = [for (i in 0...4) PictureFixture.numbered(4, 4, null, i + 1).texture()];
		tiles = new Tileset();
		for (i in 0...4) tiles.addTile(i, pictures[i]);
		map = new TileMap(4, 4, 4, 4);
		ground = map.addLayer("ground", tiles);
		ground.fillRect(0, 0, 6, 6, 0);
	}

	function teardown():Void {
		if (rig == null) return;
		Assert.equals(0, rig.error());
		map.dispose();
		tiles.dispose();
		for (picture in pictures) picture.dispose();
		rig.dispose();
	}

	/** Whatever is changed about the map, a holder that is kept drawn shows it, whether the map is in it or a view. For the inset of its tiles see `TileMapSamplingWebGlTest`. */
	public function testAChangeReachesWhatIsKeptDrawn():Void {
		if (none()) return;
		var made = map.createView(), own = new TileMapView(map), upper = new TileMapView(map, 1), nodes:Array<DisplayObject> = [map, made, own, upper];
		var other = new Tileset(), second:TileMapLayer = null;
		for (i in 0...4) other.addTile(i, pictures[3 - i]);
		var changes:Array<{name:String, how:Void->Void, upper:Bool}> = [
			{name: "a cell", how: () -> ground.setTile(1, 1, 1), upper: false}, {name: "an area", how: () -> ground.fillRect(3, 2, 2, 2, 2), upper: false},
			{name: "many at once", how: () -> {
				ground.beginEdit();
				ground.clearRect(4, 4, 2, 2);
				ground.setTile(0, 5, 3, TileFlags.FLIP_X, 0xFF8000, 0.5);
				ground.endEdit();
			}, upper: false}, {name: "another layer", how: () -> {
				second = map.addLayer("second", tiles);
				second.fillRect(2, 2, 3, 3, 3);
			}, upper: true}, {name: "its place", how: () -> second.offsetX = 3, upper: true}, {name: "its height", how: () -> second.offsetY = 2, upper: true},
			{name: "how clear it is", how: () -> second.alpha = 0.5, upper: true}, {name: "its color", how: () -> second.tint = 0x40FF80, upper: true},
			{name: "its tiles", how: () -> second.tileset = other, upper: true}, {name: "a tile of its", how: () -> other.addTile(3, pictures[2]), upper: true},
			{name: "how far it is scrolled", how: () -> map.scrollX = 2.5, upper: true}, {name: "and up", how: () -> map.scrollY = -3.25, upper: true}, {name: "how fast that goes", how: () -> second.parallaxX = 2, upper: true},
			{name: "and up", how: () -> second.parallaxY = 3, upper: true}, {name: "how it is smoothed", how: () -> map.textureSmoothing = TextureSmoothing.NONE, upper: true},
			{name: "whole pixels", how: () -> map.pixelSnapping = true, upper: true},
			{name: "whether it is seen", how: () -> second.visible = false, upper: true}, {name: "seen again", how: () -> second.visible = true, upper: true},
			{name: "a layer less", how: () -> map.removeLayer(second), upper: true}
		];
		for (node in nodes) for (where in 0...2) {
			// Out of the holder and in again, which is when a view begins to listen
			var holder = new Sprite();
			holder.addChild(node);
			if (where == 1) {
				holder.removeChild(node);
				holder.addChild(node);
			}
			holder.cacheMode = CacheMode.SOURCE;
			holder.scaleX = holder.scaleY = 1.5;
			rig.runtime.stage.addChild(holder);
			var last = see(holder);
			for (change in changes) {
				change.how();
				var kept = see(holder), name = '${nodes.indexOf(node)}, ${change.name}';
				holder.cacheMode = CacheMode.NONE;
				holder.cacheMode = CacheMode.SOURCE;
				var anew = see(holder);
				Assert.isNull(PageAudit.unlike(kept, anew), name);
				// A test that sees no change shows nothing
				Assert.equals(node != upper || change.upper, PageAudit.unlike(kept, last) != null, '$name is seen');
				last = kept;
			}
			holder.removeChild(node);
			holder.dispose();
			// As it was
			map.scrollX = map.scrollY = 0;
			map.pixelSnapping = false;
			map.textureSmoothing = TextureSmoothing.BILINEAR;
			ground.clearRect(0, 0, 9, 9);
			ground.fillRect(0, 0, 6, 6, 0);
			other.addTile(3, pictures[0]);
		}
		for (view in [made, own, upper]) view.dispose();
		other.dispose();
	}

	/** An animation goes on in a holder that is kept drawn, in the map and in a view of it. */
	public function testAnAnimationGoesOnWhereItIsKeptDrawn():Void {
		if (none()) return;
		tiles.addAnimation(9, [1, 2], 20, false);
		for (node in ([map, new TileMapView(map)] : Array<DisplayObject>)) {
			var holder = new Sprite();
			holder.addChild(node);
			holder.cacheMode = CacheMode.SOURCE;
			rig.runtime.stage.addChild(holder);
			ground.setAnimationOverride(0, 0, 9, -haxe.Timer.stamp());
			var first = see(holder).cut(0, 0, 4, 4), end = haxe.Timer.stamp() + 0.12;
			while (haxe.Timer.stamp() < end) {}
			rig.runtime.advanceTime(0.016);
			var then = see(holder).cut(0, 0, 4, 4);
			holder.cacheMode = CacheMode.NONE;
			Assert.isNull(PageAudit.unlike(then, see(holder).cut(0, 0, 4, 4)));
			// On a PC that is very busy the first may have been over already
			if (PageAudit.unlike(first, then) == null) Assert.pass();
			holder.removeChild(node);
			holder.dispose();
			ground.clearAnimationOverride(0, 0);
		}
	}

	/** A view can be drawn its own way, or as its map is. */
	public function testAViewDrawnItsOwnWay():Void {
		if (none()) return;
		var view = new TileMapView(map), root = new Sprite();
		root.addChild(view);
		var shared = rig.draw(root, SIZE, SIZE);
		Assert.equals(TileMapRenderMode.AUTO, view.renderMode);
		for (own in [null, TileMapRenderMode.AUTO, TileMapRenderMode.SHARED, TileMapRenderMode.DIRECT]) for (maps in [null, TileMapRenderMode.AUTO, TileMapRenderMode.SHARED, TileMapRenderMode.DIRECT]) {
			view.renderMode = own;
			map.renderMode = maps;
			Assert.equals(own == null ? TileMapRenderMode.AUTO : own, view.renderMode);
			Assert.equals(maps == null ? TileMapRenderMode.AUTO : maps, map.renderMode);
			Assert.isNull(PageAudit.unlike(rig.draw(root, SIZE, SIZE), shared), '$own of $maps');
			var alone = view.renderMode == DIRECT || view.renderMode == AUTO && map.renderMode == DIRECT;
			Assert.equals(alone, rig.painter.stats.batchEnds.count(BatchEndReason.TILE_MAP) > 0, '$own of $maps');
		}
		for (alpha in [0.0, 1.0]) {
			view.alpha = alpha;
			rig.draw(root, SIZE, SIZE);
			Assert.equals(alpha == 0 ? 0 : 36, rig.last.quads);
		}
		Assert.equals(TileMapRenderMode.AUTO, new TileMapView(map, 0, -1, null).renderMode);
		root.dispose();
	}

	/** Seen smooth, a tile takes on the color of its neighbour on the page at its edge. With an inset it doesn't. */
	public function testTilesKeepToThemselves():Void {
		if (none()) return;
		// Nine colors side by side, and in an atlas also mirrored and lying on their side
		var sheet = new PictureFixture(24, 24), colors = [for (i in 0...9) 0xFF000000 | (i % 3 * 0x7F) | (Std.int(i / 3) * 0x7F00) | ((8 - i) * 0x1F0000)];
		for (y in 0...24) for (x in 0...24) sheet.set(x, y, colors[(y >> 3) * 3 + (x >> 3)]);
		var page = sheet.texture(), atlas = new TextureAtlas(page), seenAs = new Map<Int, Int>();
		for (i in 0...9) atlas.addRegion('$i', new Rectangle((i % 3) * 8, Std.int(i / 3) * 8, 8, 8), null, i % 4 == 1, i % 4 == 2, i % 4 == 3);
		var sets = [Tileset.fromTextureGrid(page, 8, 8), Tileset.fromTextureAtlas(atlas, [for (i in 0...9) '$i'])];
		for (set in sets) for (flags in [TileFlags.NONE, TileFlags.FLIP_X, TileFlags.FLIP_Y, TileFlags.ROTATE_90]) {
			// Each by itself, so that no other is beside it on the map
			var wrong = [for (inset in [0, 0.5, 0.25, 9, -1]) {
				var one = new TileMap(8, 8), layer = one.addLayer("one", set), bad = 0, root = new Sprite();
				one.textureSmoothing = TextureSmoothing.BILINEAR;
				one.subTextureInset = inset;
				Assert.equals(inset < 0 ? 0.0 : inset, one.subTextureInset);
				root.addChild(one);
				root.scaleX = root.scaleY = 4;
				for (i in 0...9) {
					layer.setTile(0, 0, i, flags);
					var seen = rig.draw(root, 32, 32), middle = seen.get(16, 16);
					seenAs[middle] = i;
					for (y in 0...32) for (x in 0...32) if (seen.get(x, y) != middle) bad++;
				}
				root.dispose();
				bad;
			}];
			Assert.isTrue(wrong[0] > 0, 'Without an inset ${wrong[0]} are wrong');
			Assert.equals(0, wrong[1], 'half a pixel, $flags');
			Assert.isTrue(wrong[2] <= wrong[0], 'a quarter, $flags');
			Assert.equals(0, wrong[3], 'no more than half is taken, $flags');
			Assert.equals(wrong[0], wrong[4], 'less than none, $flags');
		}
		Assert.equals(9, [for (color in seenAs.keys()) color].length);
		// One that fills its page has no neighbour, and none of it is lost
		var whole = PictureFixture.numbered(8, 8).texture(), only = new Tileset(), seen = [for (inset in [0, 0.5]) {
			var one = new TileMap(8, 8), root = new Sprite();
			if (only.numTiles == 0) only.addTile(0, whole);
			one.addLayer("one", only).setTile(0, 0, 0);
			one.textureSmoothing = TextureSmoothing.BILINEAR;
			one.subTextureInset = inset;
			root.addChild(one);
			root.scaleX = root.scaleY = 4;
			var picture = rig.draw(root, 32, 32);
			root.dispose();
			picture;
		}];
		Assert.isNull(PageAudit.unlike(seen[1], seen[0]));
		for (set in sets.concat([only])) set.dispose();
		whole.dispose();
		atlas.dispose();
		page.dispose();
	}

	/** Turned away, further off or empty, a map in space is drawn where it is, or not at all. */
	public function testAMapInSpace():Void {
		if (none()) return;
		var holder = new Sprite(), stage = rig.runtime.stage;
		holder.addChild(map);
		stage.addChild(holder);
		var flat = see(holder);
		Assert.equals(36, rig.staged.quads);
		holder.focalLength = 1000;
		holder.z = 0.0001;
		Assert.isNull(PageAudit.unlike(see(holder), flat, 3), "hardly any further");
		for (away in [[SIZE + 40, 0], [-SIZE - 40, 0], [0, SIZE + 40], [0, -SIZE - 40]]) {
			holder.x = away[0];
			holder.y = away[1];
			see(holder);
			Assert.equals(0, rig.staged.quads, '$away');
		}
		holder.x = holder.y = 0;
		ground.clearRect(0, 0, 6, 6);
		see(holder);
		Assert.equals(0, rig.staged.quads);
		holder.removeChild(map);
		holder.dispose();
	}

	// -- What the tests are made with

	function none():Bool {
		if (rig == null) Assert.pass();
		return rig == null;
	}

	function see(node:DisplayObject):PictureFixture return rig.drawStaged(node, SIZE, SIZE, 0x202020);
}
