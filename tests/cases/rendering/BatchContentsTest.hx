package cases.rendering;

import gx.display.BlendMode;
import gx.display.DisplayObject;
import gx.display.Image;
import gx.display.Mesh;
import gx.display.Quad;
import gx.display.Sprite;
import gx.errors.RenderError;
import gx.math.Matrix;
import gx.math.Rectangle;
import gx.particles.ParticleBatch;
import gx.rendering.BatchProcessor;
import gx.rendering.BatchTextureInfo;
import gx.rendering.IndexData;
import gx.rendering.ITextureBatchCapabilityObserver;
import gx.rendering.ITextureBatchPressureObserver;
import gx.rendering.ITextureBindingObserver;
import gx.rendering.ITextureUsageObserver;
import gx.rendering.Material;
import gx.rendering.Projection3D;
import gx.rendering.RenderContext;
import gx.rendering.SDFMaterial;
import gx.rendering.SamplerState;
import gx.rendering.TextureBatchCapabilities;
import gx.rendering.TextureBatchMode;
import gx.rendering.VertexData;
import gx.textures.Texture;
import gx.textures.TextureArrayFamily;
import gx.textures.TexturePlacement;
import gx.textures.TextureSmoothing;
import lime.utils.Float32Array;
import lime.utils.UInt16Array;
import support.DrawLedger;
import support.Lot;
import support.PictureFixture;
import utest.Assert;
import utest.Test;

/**
 * Whatever is put into draws together comes out as it does by itself: every corner in its place, in its color, from its own
 * picture, sampled and blended its own way, and in the order it came. And no more draws than were needed on 24 December 2026.
 */
class BatchContentsTest extends Test {
	/** 0 to 3 are by themselves, 4 to 6 in one array, 7 and 8 in another, and 9 is by itself but lies on 3 too. **/
	var pages:Array<Texture>;
	var families:Array<TextureArrayFamily>;
	var placement:TexturePlacement;
	var lot:Lot;
	var made:Array<DisplayObject>;

	function setup():Void {
		pages = [for (i in 0...10) PictureFixture.numbered(8, 8, null, i % 6 + 1).texture()];
		families = [for (id in ["one", "two"]) new TextureArrayFamily(id)];
		for (i in 4...9) families[i < 7 ? 0 : 1].addTexture(pages[i]);
		pages.push(PictureFixture.numbered(32, 32).texture());
		placement = new TexturePlacement(pages[9].data, pages[10], new Rectangle(8, 16, 8, 8));
		pages[9].data.setPlacement(placement);
		made = [];
		lot = new Lot(1);
	}

	function teardown():Void {
		for (node in made) node.dispose();
		placement.retire();
		for (page in pages) page.dispose();
		for (family in families) family.dispose();
	}

	/** By lot, all sorts of things, with every number of textures, with arrays and without. */
	public function testTogetherAsAlone():Void {
		var joined = 0, all = 0;
		for (way in ways()) for (round in 0...40) {
			lot = new Lot(round * 31 + way.slots);
			// Much of a kind, or nothing would ever be together
			var kinds = [for (_ in 0...1 + lot.below(3)) lot.below(12)], some = lot.chance(3) ? 10 : 3, from = [for (_ in 0...some) lot.below(11) - 1];
			var things = [for (_ in 0...2 + lot.below(14)) thing(lot.pick(kinds), from)], said = 'round $round, $way, kinds $kinds of $from';
			var ledger = put(things, way), alone = [], quads = 0;
			for (one in things) {
				var by = put([one], way);
				for (corner in by.corners) alone.push(corner);
				quads += by.quads;
			}
			var wrong = DrawLedger.unlike(ledger.corners, alone);
			Assert.isNull(wrong, '$said: $wrong');
			Assert.equals(quads, ledger.quads, said);
			joined += things.length - ledger.draws.length;
			all += things.length;
			if (wrong != null) return;
		}
		Assert.isTrue(joined * 4 > all, 'Only $joined of $all joined another');
	}

	/** The corners of a textured quad, worked out by hand. */
	public function testATexturedQuadsCorners():Void {
		var projection = new Projection3D().configureRoot(new Sprite(), new Matrix());
		for (projected in [null, projection]) for (one in [
			{texture: pages[0], u: [0.0, 1.0], v: [0.0, 1.0]}, {texture: Texture.fromTexture(pages[0], new Rectangle(2, 4, 4, 2)), u: [0.25, 0.75], v: [0.5, 0.75]},
			{texture: pages[9], u: [0.25, 0.5], v: [0.5, 0.75]}, {texture: null, u: [0.0, 0.0], v: [0.0, 0.0]}
		]) for (alpha in [1.0, 0.25, 7.0, -1.0]) {
			var ledger = new DrawLedger(4, false), batch = new BatchProcessor(), shown = alpha < 0 ? 0 : alpha > 1 ? 1 : alpha;
			batch.addTexturedQuadProjected(one.texture, new Matrix(2, 0, 0, 3, 10, 20), projected, 5, 4, alpha, NORMAL, ledger);
			batch.finish(ledger);
			var at = [for (corner in ledger.corners) corner.numbers], xs = [10, 20, 20, 10, 20, 10], ys = [20, 20, 32, 20, 32, 32];
			Assert.equals(6, at.length);
			for (i in 0...at.length) {
				var right = xs[i] == 20, low = ys[i] == 32;
				near([xs[i], ys[i], one.u[right ? 1 : 0], one.v[low ? 1 : 0], shown, shown, shown, shown], at[i], '$i, $alpha');
			}
			if (one.texture == pages[9]) Assert.equals(pages[10].data, ledger.corners[0].picture);
		}
	}

	/** Nothing is drawn of what is nothing. */
	public function testNothing():Void {
		var ledger = new DrawLedger(4, true), batch = new BatchProcessor(), gone = PictureFixture.numbered(4, 4).texture(), raw = new Float32Array(32), indices = new UInt16Array(6), at = new Matrix();
		var old = keep(new Image(gone));
		gone.dispose();
		batch.addMesh(null, at, 1, ledger);
		batch.addMeshProjected(null, at, 1, new Projection3D(), ledger);
		batch.addMesh(cast old, at, 1, ledger);
		batch.addMeshProjected(cast old, at, 1, new Projection3D(), ledger);
		batch.addTexturedQuad(gone, at, 4, 4, 1, NORMAL, ledger);
		batch.addTexturedQuadProjected(gone, at, new Projection3D(), 4, 4, 1, NORMAL, ledger);
		for (size in [[0, 4], [4, 0], [-1, 4], [4, -1]]) {
			batch.addTexturedQuad(pages[0], at, size[0], size[1], 1, NORMAL, ledger);
			batch.addTexturedQuadProjected(pages[0], at, new Projection3D(), size[0], size[1], 1, NORMAL, ledger);
		}
		for (count in [[0, 6], [4, 0], [-1, 6], [4, -1]]) batch.addRawBatch(raw, count[0], indices, count[1], NORMAL, BatchTextureInfo.single(pages[0]), 1, true, ledger);
		batch.addRawBatch(null, 4, indices, 6, NORMAL, BatchTextureInfo.single(pages[0]), 1, true, ledger);
		batch.addRawBatch(raw, 4, null, 6, NORMAL, BatchTextureInfo.single(pages[0]), 1, true, ledger);
		batch.addRawBatch(raw, 4, indices, 6, NORMAL, null, 1, true, ledger);
		batch.addRawBatch(raw, 4, indices, 6, NORMAL, BatchTextureInfo.multiSampler([], raw, 4), 1, true, ledger);
		batch.addMesh(cast keep(new Mesh(new VertexData(0), new IndexData(0), new Material(pages[0]))), at, 1, ledger);
		batch.addMeshProjected(cast keep(new Mesh(new VertexData(4), new IndexData(0), new Material(pages[0]))), at, 1, new Projection3D(), ledger);
		batch.addMesh(cast keep(new ParticleBatch(pages[0], 4)), at, 1, ledger);
		batch.finish(ledger);
		Assert.same([], ledger.draws);
		// Put away without being drawn, it doesn't come later
		batch.addMesh(cast keep(new Image(pages[0])), at, 1, ledger);
		batch.reset();
		for (page in [0, 1]) batch.addMesh(cast keep(new Image(pages[page])), at, 1, ledger);
		batch.addMesh(cast keep(new Quad(4, 4)), at, 1, ledger);
		batch.reset();
		batch.addMesh(particles([0]), at, 1, ledger);
		batch.reset();
		batch.finish(ledger);
		Assert.same([], ledger.draws);
	}

	/** A draw may have 65,535 corners: the last number an index can hold means "begin again" in WebGL 2. What would be more begins another draw, and one thing that is more by itself is refused. */
	public function testAsMuchAsAnIndexCanSay():Void {
		var info = BatchTextureInfo.single(pages[0]), add = (batch:BatchProcessor, count:Int, ledger:DrawLedger) -> {
			var raw = new Float32Array(count * 8), indices = new UInt16Array(6);
			for (i in 0...count) raw[i * 8] = i;
			for (i in 0...6) indices[i] = count - 1 - i % 3;
			batch.addRawBatch(raw, count, indices, 6, NORMAL, info, 0, false, ledger);
		};
		for (counts in [{of: [40000, 25535], draws: 1}, {of: [40000, 25536], draws: 2}, {of: [65535], draws: 1}, {of: [65531, 4], draws: 1}, {of: [65532, 4], draws: 2}]) {
			var ledger = new DrawLedger(4, false), batch = new BatchProcessor();
			for (count in counts.of) add(batch, count, ledger);
			batch.finish(ledger);
			Assert.equals(counts.draws, ledger.draws.length, '${counts.of}');
			Assert.same([for (count in counts.of) for (i in 0...6) count - 1.0 - i % 3], [for (corner in ledger.corners) corner.numbers[0]]);
		}
		for (after in 0...4) {
			var ledger = new DrawLedger(4, false), batch = new BatchProcessor(), at = new Matrix();
			add(batch, 65532, ledger);
			switch (after) {
				case 0: batch.addMesh(cast keep(new Image(pages[0])), at, 1, ledger);
				case 1: batch.addTexturedQuad(pages[0], at, 4, 4, 1, NORMAL, ledger);
				case 2: batch.addTexturedQuadProjected(pages[0], at, new Projection3D(), 4, 4, 1, NORMAL, ledger);
				default: batch.addMeshProjected(cast keep(new Image(pages[0])), at, 1, new Projection3D(), ledger);
			}
			batch.finish(ledger);
			Assert.same([6, 6], ledger.draws, 'way $after');
		}
		var ledger = new DrawLedger(4, false), batch = new BatchProcessor(), large:Mesh = cast keep(new Mesh(new VertexData(65536), triangle(), new Material(pages[0])));
		Assert.raises(() -> add(batch, 65536, ledger), RenderError);
		Assert.raises(() -> batch.addMesh(large, new Matrix(), 1, ledger), RenderError);
		Assert.raises(() -> batch.addMeshProjected(large, new Matrix(), 1, new Projection3D(), ledger), RenderError);
	}

	/** Pictures by their number as in `pages`, and the draws they may take at most. -1 is a plain color. */
	public function testDrawsOfPictures():Void {
		for (one in [
			{slots: 1, arrays: false, of: [0, 0, 0], draws: 1}, {slots: 1, arrays: false, of: [0, 1, 0], draws: 3}, {slots: 2, arrays: false, of: [0, 1, 0, 1], draws: 1},
			{slots: 2, arrays: false, of: [0, 1, 2, 3], draws: 2}, {slots: 3, arrays: false, of: [0, 1, 2, 3], draws: 2}, {slots: 4, arrays: false, of: [0, 1, 2, 3, 0, 2], draws: 1},
			{slots: 4, arrays: false, of: [4, 7, 5, 0], draws: 1}, {slots: 5, arrays: false, of: [-1, 0, 1, -1, 2, 3], draws: 1}, {slots: 4, arrays: false, of: [-1, -1], draws: 1},
			{slots: 1, arrays: true, of: [4, 5, 6, 4], draws: 1}, {slots: 1, arrays: true, of: [4, 7], draws: 2}, {slots: 2, arrays: true, of: [4, 7, 5, 8, 6], draws: 1},
			{slots: 2, arrays: true, of: [4, 5, 7, 8, 6], draws: 1}, {slots: 4, arrays: true, of: [0, 4, 1], draws: 3}, {slots: 4, arrays: true, of: [0, 1, 4, 5, 7], draws: 2},
			// What lies on a page is that page
			{slots: 1, arrays: false, of: [9, 10, 9], draws: 1}, {slots: 2, arrays: false, of: [9, 0, 10], draws: 1}
		]) for (kind in [0, 3, 4, 5, 8]) {
			if (kind != 0 && kind != 3 && one.of.contains(-1)) continue;
			// Particles don't go into two arrays at once, nor onto a page they lie on
			if (kind == 8 && one.of.contains(9)) continue;
			var ledger = put([for (page in one.of) of(kind, [page], NORMAL)], {slots: one.slots, arrays: one.arrays, additive: false, fast: false, sampling: false});
			var most = kind == 8 && one.arrays && one.of.contains(7) && one.slots > 1 ? one.of.length : one.draws;
			Assert.isTrue(ledger.draws.length <= most, 'kind $kind, $one: ${ledger.draws.length} draws');
		}
	}

	/** Of raw corners that name several pictures each. `in`: a list of pictures is textures, or arrays if they are in some. */
	public function testDrawsOfRawCorners():Void {
		for (one in [
			{slots: 4, arrays: false, of: [[0, 1], [1, 2]], draws: 1}, {slots: 3, arrays: false, of: [[0, 1], [1, 2], [0, 2]], draws: 1}, {slots: 2, arrays: false, of: [[0, 1], [1, 0]], draws: 1},
			{slots: 4, arrays: false, of: [[0], [1, 2], [3], [0]], draws: 1}, {slots: 3, arrays: false, of: [[0], [1, 0, 2], [0]], draws: 1},
			{slots: 1, arrays: true, of: [[4, 5], [6, 4], [5]], draws: 1}, {slots: 1, arrays: true, of: [[4], [6, 5], [5]], draws: 1}, {slots: 2, arrays: true, of: [[4, 5], [7, 8], [4]], draws: 1},
			{slots: 2, arrays: true, of: [[4], [7, 8], [5]], draws: 1}, {slots: 2, arrays: true, of: [[4, 5], [7], [8, 7]], draws: 2}, {slots: 2, arrays: true, of: [[4, 7], [5, 8], [6]], draws: 1},
			{slots: 2, arrays: true, of: [[4, 7], [7, 8], [5, 6]], draws: 1}
		]) {
			var ledger = put([for (list in one.of) raw(list, NORMAL, true, new SamplerState())], {slots: one.slots, arrays: one.arrays, additive: false, fast: false, sampling: false});
			Assert.isTrue(ledger.draws.length <= one.draws, '$one: ${ledger.draws.length} draws');
			var order = [for (corner in ledger.corners) corner.picture], should = [for (list in one.of) for (page in list) for (_ in 0...6) pages[page].data];
			Assert.isTrue(order.length == should.length && ![for (i in 0...order.length) order[i] == should[i]].contains(false), '$one: other pictures');
		}
	}

	/** A priority keeps a picture out of draws with others, but not with those in its own array. */
	public function testAPrioritySplits():Void {
		var way:BatchWay = {slots: 4, arrays: true, additive: false, fast: false, sampling: false}, images = (list:Array<Int>) -> put([for (page in list) of(0, [page], NORMAL)], way).draws.length;
		for (i in [1, 5]) pages[i].data.multiBatchPriority = 2;
		Assert.equals(1, images([0, 2, 3]));
		Assert.equals(3, images([0, 1, 2]));
		Assert.equals(2, images([0, 2, 1, 1]));
		Assert.equals(1, images([4, 5, 6]));
		Assert.equals(2, images([5, 7]));
		pages[2].data.multiBatchPriority = -1;
		Assert.equals(1, images([0, 2, 3]));
		var batch = new BatchProcessor(), ledger = new DrawLedger(4, true);
		for (page in [0, 1, 2]) batch.addMesh(cast keep(new Image(pages[page])), new Matrix(), 1, ledger);
		batch.finish(ledger);
		Assert.equals(2, batch.getMultiBatchPrioritySplitCount());
		batch.beginFrameMetrics();
		Assert.equals(0, batch.getMultiBatchPrioritySplitCount());
	}

	/** Corners that name their pictures are refused whole when one of them can't be right, before anything is drawn. */
	public function testRawCornersThatCannotBe():Void {
		var ledger = new DrawLedger(4, false), batch = new BatchProcessor();
		var add = (selectors:Array<Float>, indices:Array<Int>, corners:Int, ?textures:Array<Texture>) -> batch.addRawBatch(new Float32Array(corners * 8), corners, new UInt16Array(indices), indices.length, NORMAL,
			BatchTextureInfo.sourceLocal(textures != null ? textures : [pages[0], pages[1]], selectors == null ? null : new Float32Array(selectors), selectors == null ? corners : selectors.length), 0, false, ledger);
		for (bad in [{s: [2.0, 2, 2], i: [0, 1, 2]}, {s: [-1.0, -1, -1], i: [0, 1, 2]}, {s: [0.5, 0.5, 0.5], i: [0, 1, 2]}, {s: [0.0, 0, 2], i: [0, 1, 2]}, {s: [0.0, 0, -1], i: [0, 1, 2]}, {s: [0.0, 0.5, 0], i: [0, 1, 2]}, {s: [0.0, 0], i: [0, 1, 2]}, {s: null, i: [0, 1, 2]}, {s: [0.0, 0, 1], i: [0, 1, 2]},
			{s: [0.0, 1, 0], i: [0, 1, 2]}, {s: [0.0, 0, 0], i: [0, 1]}, {s: [0.0, 0, 0], i: [0, 1, 3]}, {s: [0.0, 0, 0], i: [3, 1, 0]}, {s: [0.0, 0, 0], i: [0, 3, 1]}])
			Assert.raises(() -> add(bad.s, bad.i, 3), RenderError, '$bad');
		for (all in [[0.0, 0, 1], [1.0, 1, 1]]) Assert.raises(() -> add(all, [0, 1, 2], 3, [pages[0], null]), RenderError);
		Assert.raises(() -> add([for (_ in 0...65536) 0.0], [0, 1, 2], 65536), RenderError);
		batch.finish(ledger);
		Assert.same([], ledger.draws);
		add([0.0, 0, 0], [0, 1, 2], 3);
		batch.finish(ledger);
		Assert.same([3], ledger.draws);
	}

	/** Who watches hears of every picture in use, and which ones there was no room for in one draw. */
	public function testAWatcherHears():Void {
		var ear = new Watcher(), batch = new BatchProcessor(), ledger = new DrawLedger(2, false), image = (page:Int, ?blend:BlendMode) -> {
			var made = new Image(pages[page]);
			if (blend != null) made.blendMode = blend;
			batch.addMesh(cast keep(made), new Matrix(), 1, ledger);
		};
		batch.textureUsageObserver = ear;
		for (page in [0, 1, 2, 3, 3]) image(page);
		batch.finish(ledger);
		Assert.same([0, 1, 2, 3, 3], ear.numbers(ear.seen, pages));
		Assert.equals(1, ear.told.length);
		Assert.same([0, 1, 2, 3], ear.numbers(ear.told[0].textures, pages));
		Assert.equals(2, ear.told[0].capacity);
		Assert.equals(1, ear.told[0].breaks);
		// Not when another blend ended it, nor when there are more than it wants to hear of
		for (page in [0, 1]) image(page);
		image(2, BlendMode.ADD);
		batch.finish(ledger);
		Assert.equals(1, ear.told.length);
		for (i in 0...12) image(i % 4);
		batch.finish(ledger);
		Assert.equals(1, ear.told.length);
		// And again after that
		for (page in [3, 2, 1]) image(page);
		batch.finish(ledger);
		Assert.same([3, 2, 1], ear.numbers(ear.told[1].textures, pages));
		// What is in raw corners is told as it is bound
		ear.seen = [];
		raw([0, 2], NORMAL, true, new SamplerState())(batch, ledger);
		batch.addTexturedQuad(pages[1], new Matrix(), 4, 4, 1, NORMAL, ledger);
		batch.finish(ledger);
		Assert.same([0, 2, 1], [for (page in ear.numbers(ear.seen, pages)) if (page >= 0) page]);
		Assert.equals(1, ear.bound);
		batch.textureUsageObserver = null;
		image(0);
		batch.finish(ledger);
		Assert.equals(3, [for (page in ear.numbers(ear.seen, pages)) if (page >= 0) page].length);
	}

	/** Who wants to know is also told what the card could have taken: textures and arrays in a draw, and whether parts of a page would do. */
	public function testAWatcherIsToldOfTheCard():Void {
		var repeated = (page:Int) -> mesh(new Image(pages[page]), new Matrix(), 1, NORMAL, new SamplerState(TextureSmoothing.BILINEAR, true), null);
		var distances = (page:Int, shadow:Bool) -> {
			var one = new Image(pages[page]), material = new SDFMaterial(0.2, 0.5);
			if (shadow) material.setupDropShadow(0.2, 2, 1, 0x102030, 0.5);
			material.texture = pages[page];
			one.material = material;
			return mesh(one, new Matrix(), 1, NORMAL, new SamplerState(), null);
		};
		var beyond = (page:Int) -> {
			var one = new Image(pages[page]);
			one.vertexData.setTexCoords(3, 2, 2);
			return mesh(one, new Matrix(), 1, NORMAL, new SamplerState(), null);
		};
		var plain = mesh(new Quad(4, 4), new Matrix(), 1, NORMAL, new SamplerState(), null), three = [0, 1, 2];
		var both = raw([0, 1], NORMAL, true, new SamplerState());
		var wait = {textures: 2, arrays: 0, regions: true, standard: true, capacity: 2};
		var third = new TextureArrayFamily("three"), more = [for (_ in 0...2) PictureFixture.numbered(8, 8).texture()];
		for (page in more) third.addTexture(page);
		for (one in [
			{name: "pictures", arrays: false, sampling: false, of: three.map(picture), told: wait, old: true},
			{name: "where there are arrays", arrays: true, sampling: false, of: three.map(picture), told: {textures: 2, arrays: 2, regions: true, standard: true, capacity: 2}, old: true},
			{name: "repeated", arrays: false, sampling: false, of: three.map(repeated), told: {textures: 2, arrays: 0, regions: false, standard: true, capacity: 2}, old: true},
			{name: "distances", arrays: true, sampling: false, of: [for (page in three) distances(page, false)], told: {textures: 2, arrays: 1, regions: true, standard: false, capacity: 2}, old: true},
			// Its shadow is cut off at the picture's edge only where the card is told where that is
			{name: "shadows", arrays: true, sampling: true, of: [for (page in three) distances(page, true)], told: {textures: 2, arrays: 1, regions: true, standard: false, capacity: 2}, old: true},
			{name: "shadows without", arrays: true, sampling: false, of: [for (page in three) distances(page, true)], told: {textures: 2, arrays: 1, regions: false, standard: false, capacity: 2}, old: false},
			{name: "distances in two arrays", arrays: true, sampling: false, of: [for (page in [4, 7]) distances(page, false)], told: {textures: 2, arrays: 1, regions: true, standard: false, capacity: 1}, old: true},
			{name: "three arrays", arrays: true, sampling: false, of: [picture(4), picture(7), mesh(new Image(more[0]), new Matrix(), 1, NORMAL, new SamplerState(), null)], told: {textures: 2, arrays: 2, regions: true, standard: true, capacity: 2}, old: true},
			{name: "beyond the edge", arrays: false, sampling: false, of: [picture(0), picture(1), beyond(2)], told: {textures: 2, arrays: 0, regions: false, standard: true, capacity: 2}, old: true},
			{name: "distances in one array", arrays: true, sampling: false, of: [for (page in [4, 5]) distances(page, false)], told: null, old: true},
			{name: "of a priority", arrays: false, sampling: false, of: three.map(picture), told: {textures: 2, arrays: 0, regions: false, standard: true, capacity: 2}, old: true},
			// A plain color is drawn from a white pixel, which never lies on a page
			{name: "with a plain color", arrays: false, sampling: false, of: [picture(0), picture(1), plain, picture(2)], told: {textures: 2, arrays: 0, regions: false, standard: true, capacity: 2}, old: true},
			// Not all of what was used is known then
			{name: "with corners that name theirs", arrays: false, sampling: false, of: [both, picture(2)], told: null, old: true}
		]) for (judges in [true, false]) {
			for (page in three) pages[page].data.multiBatchPriority = one.name == "of a priority" ? 2 : 0;
			var judge = new Judge(), ear = new Watcher(), batch = new BatchProcessor(), ledger = new DrawLedger(2, one.arrays, false, false, one.sampling);
			batch.textureUsageObserver = judges ? judge : ear;
			for (again in 0...2) {
				for (thing in one.of) thing(batch, ledger);
				batch.finish(ledger);
			}
			if (!judges) {
				Assert.equals(one.told != null && one.old ? 2 : 0, ear.told.length, one.name);
				continue;
			}
			Assert.equals(one.told == null ? 0 : 2, judge.told.length, one.name);
			for (is in judge.told) Assert.same(one.told, {textures: is.card.textureSlots, arrays: is.card.arraySlots, regions: is.card.allowsRegions, standard: is.card.standardBatchShaders, capacity: is.capacity}, one.name);
			Assert.equals(0, judge.plainly, one.name);
		}
		for (page in more) page.dispose();
		third.dispose();
	}

	/** Of each picture there was no room for it is told how it's smoothed, and whether it could be drawn from a part of a page. */
	public function testAWatcherIsToldOfEachPicture():Void {
		var one = (page:Int, smoothing:TextureSmoothing, ?again:Bool) -> mesh(new Image(pages[page]), new Matrix(), 1, NORMAL, new SamplerState(smoothing, again), null);
		var sharp = (page:Int) -> one(page, TextureSmoothing.NONE), smooth = (page:Int) -> one(page, TextureSmoothing.BILINEAR);
		var plain = mesh(new Quad(4, 4), new Matrix(), 1, NORMAL, new SamplerState(), null), white = mesh(new Image(Texture.sharedWhitePixel()), new Matrix(), 1, NORMAL, new SamplerState(), null);
		var beyond = new Image(pages[1]);
		beyond.vertexData.setTexCoords(3, 2, 2);
		var outside = mesh(beyond, new Matrix(), 1, NORMAL, new SamplerState(TextureSmoothing.NONE), null);
		for (one in [
			{name: "all alike", of: [sharp(0), sharp(1), sharp(2)], told: [0, 1, 2], alike: [0, 0, 0], parts: [true, true, true], breaks: 1, old: true},
			{name: "sharp and smooth", of: [sharp(0), smooth(1), sharp(2), smooth(3)], told: [0, 1, 2, 3], alike: [0, 1, 0, 1], parts: [true, true, true, true], breaks: 1, old: false},
			// As a background is, with sprites on it
			{name: "one that repeats first", of: [one(0, TextureSmoothing.NONE, true), sharp(1), sharp(2), sharp(3), sharp(1)], told: [0, 1, 2, 3, 1], alike: [0, 1, 1, 1, 1], parts: [false, true, true, true, true], breaks: 2, old: false},
			{name: "one beyond its edge", of: [sharp(0), outside, sharp(2)], told: [0, 1, 2], alike: [0, 0, 0], parts: [true, false, true], breaks: 1, old: true},
			{name: "plain colors", of: [plain, sharp(0), sharp(1), white, sharp(2)], told: [-1, 0, 1, -1, 2], alike: [-1, 0, 0, -1, 0], parts: [false, true, true, false, true], breaks: 2, old: true}
		]) {
			var judge = new Judge(), ear = new Watcher(), ledger = new DrawLedger(2, false);
			for (watcher in [(judge : ITextureUsageObserver), ear]) {
				var batch = new BatchProcessor();
				batch.textureUsageObserver = watcher;
				for (thing in one.of) thing(batch, ledger);
				batch.finish(ledger);
			}
			// Who can't be told how they are smoothed isn't told of those that aren't smoothed alike
			Assert.equals(one.old ? 1 : 0, ear.told.length, one.name);
			Assert.equals(1, judge.told.length, one.name);
			if (judge.told.length != 1) continue;
			var is = judge.told[0], ways:Array<Int> = [], count = one.told.length;
			Assert.same(one.told, [for (texture in is.textures) pages.indexOf(texture)], one.name);
			Assert.equals(one.breaks, is.breaks, one.name);
			Assert.same(one.alike, [for (i in 0...count) {
				var way = is.card.samplingOf(i);
				if (way == TextureBatchCapabilities.SAMPLED_ANY_WAY) -1;
				else {
					if (!ways.contains(way)) ways.push(way);
					ways.indexOf(way);
				}
			}], one.name);
			Assert.same(one.parts, [for (i in 0...count) is.card.allowsRegion(i)], one.name);
			Assert.equals(!one.parts.contains(false), is.card.allowsRegions, one.name);
		}
	}

	/** Corners that are said to be plain quads and aren't are drawn as they are all the same. */
	public function testQuadsThatAreNot():Void {
		for (at in -1...12) {
			var corners = corners(2), order = [for (i in 0...12) (i < 6 ? 0 : 4) + QUAD[i % 6]], ledger = new DrawLedger(4, false), batch = new BatchProcessor();
			if (at >= 0) order[at] = (at < 6 ? 0 : 4) + (QUAD[at % 6] + 1) % 4;
			batch.addRawBatch(corners, 8, new UInt16Array(order), 12, NORMAL, BatchTextureInfo.sourceLocal([pages[0], pages[1]], new Float32Array([0, 0, 0, 0, 1, 1, 1, 1]), 8), 2, true, ledger);
			batch.finish(ledger);
			Assert.same([for (i in order) corners[i * 8]], [for (corner in ledger.corners) corner.numbers[0]], 'index $at');
			Assert.same([for (i in 0...12) i < 6 ? 0 : 1], [for (corner in ledger.corners) corner.picture == pages[0].data ? 0 : 1]);
		}
	}

	/** A picture that is named twice takes one place, and so does an array. */
	public function testNamedTwice():Void {
		var again = Texture.fromTexture(pages[1], new Rectangle(0, 0, 4, 4)), selectors = new Float32Array([0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 2, 2]);
		for (one in [{names: [pages[1], again, pages[2]], slots: 3, draws: 1}, {names: [pages[1], pages[2], again], slots: 3, draws: 1}, {names: [again, pages[1], pages[0]], slots: 2, draws: 1}, {names: [pages[1], pages[2], pages[3]], slots: 3, draws: 2}])
			for (alone in [true, false]) {
				var ledger = new DrawLedger(one.slots, false), batch = new BatchProcessor();
				(alone ? picture(0) : raw([0], NORMAL, true, new SamplerState()))(batch, ledger);
				batch.addRawBatch(corners(3), 12, indices(3, true), 18, NORMAL, BatchTextureInfo.multiSampler(one.names, selectors, 12), 3, true, ledger);
				batch.finish(ledger);
				// A picture that waits for others isn't joined by corners that name several
				if (!alone) Assert.equals(one.draws, ledger.draws.length);
				Assert.same([0].concat([for (name in one.names) [for (i in 0...10) pages[i].data].indexOf(name.data)]), [for (i in 0...4) [for (k in 0...10) pages[k].data].indexOf(ledger.corners[i * 6].picture)]);
			}
		// The one array under two names, and another
		var layers = new Float32Array([for (i in 0...12) i < 8 ? 0 : 1]), ledger = new DrawLedger(2, true), batch = new BatchProcessor();
		picture(4)(batch, ledger);
		picture(7)(batch, ledger);
		batch.addRawBatch(corners(3), 12, indices(3, true), 18, NORMAL, BatchTextureInfo.multiArraySampler([pages[7], pages[7], pages[4]], [families[1], families[1], families[0]], selectors, 12, layers, 12), 3, true, ledger);
		batch.finish(ledger);
		Assert.equals(1, ledger.draws.length);
		Assert.same([4, 7, 7, 7, 5], [for (i in 0...5) [for (page in pages) page.data].indexOf(ledger.corners[i * 6].picture)]);
	}

	/** Pictures made of distances are drawn for the size they have on the screen, so only those of one size go together. */
	public function testDistancesOfTwoSizes():Void {
		var ledger = null, sizes = (list:Array<Float>, ?space:Projection3D) -> {
			ledger = new DrawLedger(4, false);
			var batch = new BatchProcessor();
			for (size in list) {
				var one = new Image(pages[0]), material = new SDFMaterial(0.2, 0.5);
				material.texture = pages[0];
				one.material = material;
				mesh(one, new Matrix(size, 0, 0, size), 1, NORMAL, new SamplerState(), space)(batch, ledger);
			}
			batch.finish(ledger);
			return [for (draw in ledger.draws) Std.int(draw / 6)];
		};
		for (one in [{of: [1.0, 1], draws: [2]}, {of: [1.0, 2], draws: [1, 1]}, {of: [2.0, 2, 2], draws: [3]}, {of: [2.0, 2, 1], draws: [2, 1]}, {of: [1.0, 2, 2, 1], draws: [1, 2, 1]}]) {
			Assert.same(one.draws, sizes(one.of), '${one.of}');
			Assert.same(one.of, [for (i in 0...one.of.length) ledger.corners[i * 6].scale]);
		}
		Assert.same([2], sizes([1, 2], projection()));
	}

	/** Where light that is added can be drawn along with the rest, it is by having no alpha, whatever it is made of. */
	public function testLightWithTheRest():Void {
		var corners = new VertexData(3);
		for (i in 0...3) {
			corners.setColor(i, 0xffffff);
			corners.setAlpha(i, 1);
		}
		for (space in [null, projection()]) for (kind in 0...4) {
			var light = (blend:BlendMode) -> return (switch (kind) {
				case 0: mesh(new Image(pages[0]), new Matrix(), 0.5, blend, new SamplerState(), space);
				case 1: mesh(new Mesh(corners, triangle(), new Material(pages[0])), new Matrix(), 0.5, blend, new SamplerState(), space);
				case 2: mesh(new Quad(4, 4), new Matrix(), 0.5, blend, new SamplerState(), space);
				default: (batch:BatchProcessor, ledger:DrawLedger) -> batch.addTexturedQuadProjected(pages[0], new Matrix(), space, 4, 4, 0.5, blend, ledger);
			} : BatchThing);
			for (additive in [true, false]) {
				var ledger = put([light(NORMAL), light(ADD), light(NORMAL)], {slots: 4, arrays: false, additive: additive, fast: false, sampling: false}), each = Std.int(ledger.corners.length / 3);
				Assert.equals(additive ? 1 : 3, ledger.draws.length, 'kind $kind');
				for (i in 0...3) {
					var corner = ledger.corners[i * each];
					Assert.equals(additive && i == 1, corner.numbers[7] == 0 && corner.numbers[4] > 0, 'kind $kind, $i');
					Assert.equals((additive || i != 1 ? NORMAL : ADD : String), corner.blend);
				}
			}
		}
	}

	/** A picture that lies on a page is drawn from there, but by itself where it is drawn beyond its edge, as the page goes on there. */
	public function testBeyondItsEdge():Void {
		for (one in [{u: 0.0, v: 0.0, within: true}, {u: 1.0, v: 1.0, within: true}, {u: 1.5, v: 0.5, within: false}, {u: 0.5, v: 1.5, within: false}, {u: -0.5, v: 0.5, within: false}, {u: 0.5, v: -0.5, within: false}])
			for (way in 0...4) {
				var ledger = new DrawLedger(4, false, false, false, true), batch = new BatchProcessor(), said = '$one, way $way', shown = new Image(pages[9]);
				shown.vertexData.setTexCoords(2, one.u, one.v);
				if (way == 3) {
					var material = new SDFMaterial(0.2, 0.5);
					material.setupDropShadow(0.2, 2, 1, 0x102030, 0.5);
					material.texture = pages[9];
					shown.material = material;
				}
				if (way == 1) {
					var raw = corners(1);
					for (i in 0...4) raw[i * 8 + 2] = raw[i * 8 + 3] = 0.5;
					raw[2 * 8 + 2] = one.u;
					raw[2 * 8 + 3] = one.v;
					batch.addRawBatch(raw, 4, indices(1, true), 6, NORMAL, BatchTextureInfo.single(pages[9]), 1, true, ledger);
				} else mesh(shown, new Matrix(), 1, NORMAL, new SamplerState(), way == 2 ? new Projection3D() : null)(batch, ledger);
				batch.finish(ledger);
				var corner = [for (corner in ledger.corners) if (corner.picture != null) corner][way == 1 ? 2 : 0];
				Assert.equals((one.within ? pages[10] : pages[9]).data, corner.picture, said);
				// Its place on the page is 8, 16 of 32, and it is 8 wide
				var there = [for (corner in ledger.corners) if (Math.abs(corner.numbers[2] - (one.within ? 0.25 + one.u / 4 : one.u)) < 0.0001 && Math.abs(corner.numbers[3] - (one.within ? 0.5 + one.v / 4 : one.v)) < 0.0001) corner];
				Assert.isTrue(there.length > 0, said);
				if (way == 3) near(one.within ? [0.265625, 0.515625, 0.484375, 0.734375, 0.03125, 0.03125] : [0.0625, 0.0625, 0.9375, 0.9375, 0.125, 0.125], corner.numbers.slice(corner.numbers.length - 6), said);
			}
	}

	/** Why a draw ended is told: with a picture that is sampled in two ways it is that, however it comes. */
	public function testWhyTheyEnd():Void {
		var sharp = new SamplerState(TextureSmoothing.NONE), smooth = new SamplerState(TextureSmoothing.BILINEAR);
		var ways:Array<(page:Int, sampler:SamplerState, blend:BlendMode) -> BatchThing> = [
			(page, sampler, blend) -> mesh(new Image(pages[page]), new Matrix(), 1, blend, sampler, null),
			(page, sampler, blend) -> (batch:BatchProcessor, ledger:DrawLedger) -> batch.addTexturedQuad(pages[page], new Matrix(), 4, 4, 1, blend, ledger, sampler),
			(page, sampler, blend) -> raw([page], blend, true, sampler)
		];
		for (first in 0...3) for (second in 0...3) {
			var ends = (one:BatchThing, two:BatchThing, arrays:Bool, slots:Int) -> {
				var ledger = new DrawLedger(slots, arrays), batch = new BatchProcessor();
				one(batch, ledger);
				two(batch, ledger);
				batch.finish(ledger);
				return batch.ends.toString();
			}, said = '$first then $second';
			Assert.equals("frame_end 1", ends(ways[first](0, smooth, NORMAL), ways[second](0, smooth, NORMAL), false, 1), said);
			Assert.equals("frame_end 1, sampling 1", ends(ways[first](0, smooth, NORMAL), ways[second](0, sharp, NORMAL), false, 1), said);
			Assert.equals("blend_mode 1, frame_end 1", ends(ways[first](0, smooth, NORMAL), ways[second](0, smooth, MULTIPLY), false, 1), said);
		}
	}

	// -- What the tests are made with

	function picture(page:Int):BatchThing return mesh(new Image(pages[page]), new Matrix(), 1, NORMAL, new SamplerState(), null);

	static function ways():Array<BatchWay> {
		var all:Array<BatchWay> = [];
		for (slots in [1, 2, 3, 8]) for (arrays in [false, true]) for (additive in [false, true])
			all.push({slots: slots, arrays: arrays, additive: additive, fast: slots == 3, sampling: slots != 2});
		return all;
	}

	/** In a batcher so small that it must grow with nearly everything. **/
	static function put(things:Array<BatchThing>, way:BatchWay):DrawLedger {
		var ledger = new DrawLedger(way.slots, way.arrays, way.additive, way.fast, way.sampling), batch = new BatchProcessor(4, 6);
		for (one in things) one(batch, ledger);
		batch.finish(ledger);
		return ledger;
	}

	function thing(kind:Int, from:Array<Int>):BatchThing return of(kind, from, lot.chance(10) ? lot.pick([BlendMode.ADD, BlendMode.MULTIPLY]) : BlendMode.NORMAL, true);

	/** `varied`: with a place, a size, a color and a sampling by lot. **/
	function of(kind:Int, from:Array<Int>, blend:BlendMode, varied:Bool = false):BatchThing {
		var page = lot.pick(from), pictured = page < 0 ? 0 : page, alpha = varied && lot.chance(2) ? 0.5 : 1.0;
		var at = varied ? new Matrix(1 + lot.below(3), lot.below(2), lot.below(2), 1 + lot.below(3), lot.below(50), lot.below(50)) : new Matrix();
		var sampler = new SamplerState(varied && lot.chance(8) ? TextureSmoothing.NONE : TextureSmoothing.BILINEAR, varied && lot.chance(16));
		switch (kind) {
			case 0 | 1 | 2: // a picture, or a plain color
				var one:Quad = page < 0 ? new Quad(4, 5, lot.below(0x1000000)) : new Image(pages[page]);
				if (varied && lot.chance(3)) for (corner in 0...4) one.vertexData.setColor(corner, lot.below(0x1000000));
				return mesh(one, at, alpha, blend, sampler, kind == 2 ? projection() : null);
			case 3 | 4: // a textured quad
				var projected = kind == 4 && varied ? projection() : null, width = varied ? 1 + lot.below(9) : 4;
				return (batch, ledger) -> batch.addTexturedQuadProjected(page < 0 ? null : pages[page], at, projected, width, 5, alpha, blend, ledger, sampler);
			case 5: // raw corners of one picture
				return raw([pictured], blend, !varied || lot.chance(2), sampler);
			case 6: // and of several, all of which are in arrays, or none
				var first = pictured, others = [first].concat([for (other in from) if (other >= 0 && (pages[other].data.arrayFamily == null) == (pages[first].data.arrayFamily == null)) other]);
				return raw([first].concat([for (_ in 0...lot.below(3)) lot.pick(others)]), blend, lot.chance(2), sampler);
			case 7: // the same by their own names
				var list = [pictured].concat([for (_ in 0...lot.below(4)) pictured == 0 ? lot.below(3) : pictured]), square = lot.chance(2), count = list.length;
				var names = [for (i in 0...count) if (list.indexOf(list[i]) == i) list[i]], corners = corners(count), selectors = new Float32Array(count * 4);
				for (i in 0...count * 4) selectors[i] = names.indexOf(list[i >> 2]);
				var info = BatchTextureInfo.sourceLocal([for (name in names) pages[name]], selectors, count * 4), indices = indices(count, square);
				return (batch, ledger) -> batch.addRawBatch(corners, count * 4, indices, count * 6, blend, info, count, square, ledger, sampler);
			case 8: // particles
				var cloud = particles(varied && lot.chance(2) ? [pictured, lot.pick(from) < 0 ? 0 : lot.pick([for (other in from) other < 0 ? 0 : other])] : [pictured]);
				return mesh(cloud, at, alpha, blend, sampler, null);
			case 9 | 10: // a picture made of distances
				var one = new Image(pages[pictured], lot.below(0x1000000)), material = new SDFMaterial(0.2, 0.5);
				if (kind == 10) material.setupDropShadow(0.2, 2, 1, 0x102030, 0.5) else if (lot.chance(2)) material.setupOutline(0.25, 0x203040, 1);
				material.texture = pages[pictured];
				one.material = material;
				return mesh(one, new Matrix(1 + lot.below(2), 0, 0, 1, lot.below(9), 3), alpha, blend, sampler, lot.chance(4) ? projection() : null);
			default: // a triangle, which isn't made of quads
				var data = new VertexData(3);
				for (i in 0...3) {
					data.setPosition(i, lot.below(30), lot.below(30));
					// Beyond its edge a picture can't be drawn from a page it lies on
					data.setTexCoords(i, lot.part() * (page % 2 == 0 ? 1 : 1.5), lot.part());
					data.setColor(i, lot.below(0x1000000));
					data.setAlpha(i, lot.part());
				}
				return mesh(new Mesh(data, triangle(), new Material(page < 0 ? null : pages[page])), at, alpha, blend, sampler, lot.chance(3) ? projection() : null);
		}
	}

	function mesh(one:Mesh, at:Matrix, alpha:Float, blend:BlendMode, sampler:SamplerState, projection:Projection3D):BatchThing {
		keep(one);
		one.blendMode = blend;
		one.material.samplerState.copyFrom(sampler);
		return (batch, ledger) -> if (projection != null) batch.addMeshProjected(one, at, alpha, projection, ledger) else batch.addMesh(one, at, alpha, ledger);
	}

	/** A quad of each picture, bound as they have to be: by itself, as textures, or in one or two arrays. **/
	function raw(list:Array<Int>, blend:BlendMode, square:Bool, sampler:SamplerState):BatchThing {
		var count = list.length, corners = corners(count), indices = indices(count, square), first = new Float32Array(count * 4), second = new Float32Array(count * 4), names:Array<Int> = [];
		for (page in list) if (!names.contains(page)) names.push(page);
		var inside:Array<TextureArrayFamily> = [];
		for (page in names) if (pages[page].data.arrayFamily != null && !inside.contains(pages[page].data.arrayFamily)) inside.push(pages[page].data.arrayFamily);
		for (i in 0...count * 4) {
			var page = pages[list[i >> 2]].data;
			first[i] = inside.length == 0 ? names.indexOf(list[i >> 2]) : inside.length == 1 ? page.arrayFamilyLayer : inside.indexOf(page.arrayFamily);
			second[i] = page.arrayFamilyLayer;
		}
		return (batch, ledger) -> {
			// As a caller does, who asks what there is before
			var arrays = ledger.supportsTextureArrays(), slots = ledger.getMaxBatchTextureSlots();
			var several = (bound:Int) -> for (i in 0...count) {
				// There is no room for them all in one
				var part = new Float32Array(32), four = new UInt16Array([for (k in 0...6) square ? QUAD[k] : 3 - QUAD[k]]);
				for (k in 0...32) part[k] = corners[i * 32 + k];
				batch.addRawBatch(part, 4, four, 6, blend, BatchTextureInfo.single(pages[list[i]]), 1, square, ledger, sampler);
			};
			if (names.length == 1 && count == 1) several(1);
			else if (inside.length == 0 || !arrays) {
				if (names.length > slots) several(names.length);
				else {
					var plain = new Float32Array([for (i in 0...count * 4) names.indexOf(list[i >> 2]) * 1.0]);
					batch.addRawBatch(corners, count * 4, indices, count * 6, blend, BatchTextureInfo.multiSampler([for (name in names) pages[name]], plain, count * 4), count, square, ledger, sampler);
				}
			} else if (inside.length == 1) batch.addRawBatch(corners, count * 4, indices, count * 6, blend, BatchTextureInfo.textureArray(inside[0], first, count * 4), count, square, ledger, sampler);
			else if (inside.length > slots) several(inside.length);
			else batch.addRawBatch(corners, count * 4, indices, count * 6, blend, BatchTextureInfo.multiArraySampler([for (family in inside) new Texture(family.getTextureDataAt(0))], inside, first, count * 4, second, count * 4),
				count, square, ledger, sampler);
		};
	}

	static final QUAD = [0, 1, 2, 0, 2, 3];

	/** `count` quads, every number of which is its own. **/
	function corners(count:Int):Float32Array {
		var raw = new Float32Array(count * 32), base = lot.below(1000);
		for (i in 0...count * 4) for (k in 0...8) raw[i * 8 + k] = k < 2 ? base + i * 2 + k : ((base + i * 8 + k) % 97) / 97;
		return raw;
	}

	/** In the usual order, or else backwards, which then has to be kept. **/
	static function indices(count:Int, square:Bool):UInt16Array
		return new UInt16Array([for (i in 0...count * 6) Std.int(i / 6) * 4 + (square ? QUAD[i % 6] : 3 - QUAD[i % 6])]);

	static function triangle():IndexData {
		var data = new IndexData();
		data.addTriangle(2, 0, 1);
		return data;
	}

	function particles(of:Array<Int>):ParticleBatch {
		var cloud = new ParticleBatch(pages[of[0]], 8), count = 1 + lot.below(4);
		keep(cloud);
		for (i in 1...of.length) cloud.addTextureVariant(pages[of[i]]);
		for (i in 0...count) {
			cloud.quads.x[i] = lot.below(50);
			cloud.quads.y[i] = lot.below(50);
			cloud.quads.rotation[i] = lot.part();
			cloud.quads.scaleX[i] = cloud.quads.scaleY[i] = 1 + lot.below(3);
			cloud.quads.red[i] = lot.part();
			cloud.quads.green[i] = lot.part();
			cloud.quads.blue[i] = lot.part();
			cloud.quads.alpha[i] = lot.part();
			cloud.quads.frame[i] = i % of.length;
		}
		cloud.quads.count = count;
		cloud.setParticlesChanged();
		return cloud;
	}

	function projection():Projection3D {
		var space = new Sprite();
		keep(space);
		space.rotationY = lot.part();
		space.z = lot.below(40);
		return new Projection3D().configureRoot(space, new Matrix());
	}

	function keep<T:DisplayObject>(node:T):T {
		made.push(node);
		return node;
	}

	static function near(should:Array<Float>, is:Array<Float>, said:String, ?pos:haxe.PosInfos):Void
		for (i in 0...should.length) Assert.floatEquals(should[i], is[i], 0.0001, '$said, number $i: ${is[i]}, not ${should[i]}', pos);
}

private typedef BatchWay = {
	final slots:Int;
	final arrays:Bool;
	final additive:Bool;
	final fast:Bool;
	final sampling:Bool;
}

private typedef BatchThing = (batch:BatchProcessor, ledger:DrawLedger) -> Void;

private class Watcher implements ITextureBatchPressureObserver implements ITextureUsageObserver implements ITextureBindingObserver {
	public var seen:Array<Texture> = [];
	public var told:Array<{textures:Array<Texture>, capacity:Int, breaks:Int}> = [];
	public var bound:Int = 0;

	public function new() {}

	public function getTextureEvidenceLimit():Int return 8;

	public function textureCapacityReached(textures:Array<Texture>, capacity:Int, breaks:Int):Void told.push({textures: textures.copy(), capacity: capacity, breaks: breaks});

	public function beforeRender(context:RenderContext):Void {}

	public function observeTexture(texture:Texture):Void seen.push(texture);

	public function replayRetainedFrame():Void {}

	public function observeRawTextureBindings(info:BatchTextureInfo):Void bound++;

	/** Which of `pages` they are. **/
	public function numbers(textures:Array<Texture>, pages:Array<Texture>):Array<Int> return [for (texture in textures) pages.indexOf(texture)];
}

/** One that wants to know what the card can do as well, and isn't told without that. */
private class Judge implements ITextureBatchCapabilityObserver implements ITextureUsageObserver {
	public final told:Array<{textures:Array<Texture>, capacity:Int, breaks:Int, card:TextureBatchCapabilities}> = [];
	public var plainly:Int = 0;

	public function new() {}

	public function getTextureEvidenceLimit():Int return 8;

	public function textureCapacityReached(textures:Array<Texture>, capacity:Int, breaks:Int):Void plainly++;

	public function textureCapacityReachedWithCapabilities(textures:Array<Texture>, capacity:Int, breaks:Int, card:TextureBatchCapabilities):Void
		told.push({textures: textures.copy(), capacity: capacity, breaks: breaks, card: card});

	public function beforeRender(context:RenderContext):Void {}

	public function observeTexture(texture:Texture):Void {}

	public function replayRetainedFrame():Void {}
}
