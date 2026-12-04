package cases.rendering;

import gx._internal.lime.rendering.GLRenderContext;
import gx.display.DisplayObject;
import gx.display.Image;
import gx.display.MeshBatch;
import gx.display.QuadSection;
import gx.display.Sprite;
import gx.display.Stage;
import gx.display.TileMap;
import gx.display.TileMapRenderMode;
import gx.math.Matrix;
import gx.math.Rectangle;
import gx.particles.ParticleBatch;
import gx.rendering.Material;
import gx.rendering.Painter;
import gx.runtime.Viewport;
import gx.text.BitmapFont;
import gx.text.TextField;
import gx.text.TextFormat;
import gx.textures.DynamicTextureAtlasBuildMode;
import gx.textures.Texture;
import gx.textures.TextureTree;
import gx.textures.TextureTreeOptions;
import gx.textures.Tileset;
import lime.graphics.opengl.GL;
import support.PictureFixture;
import utest.Assert;
import utest.Test;

/** While a tree is tidied, nothing that is drawn from it looks any different; and of pages in arrays, only their own layer is sent. */
@:access(lime.graphics.opengl.GL)
@:access(gx._internal.lime.rendering.GLRenderContext)
class TidyingWebGlTest extends Test {
	#if (js && html5)
	static inline final SIZE = 128;
	static inline final PAGE = 64;

	var previous:lime.graphics.WebGLRenderContext;
	var context:Null<GLRenderContext>;
	var painter:Painter;
	var native:js.html.webgl.WebGL2RenderingContext;
	var tree:TextureTree;
	var seed = 1;
	/** What was sent to the graphics card since it was last set to 0. */
	var bytes = 0;

	public function setup():Void {
		previous = GL.context;
		context = null;
		tree = null;
		var canvas = js.Browser.document.createCanvasElement();
		canvas.width = canvas.height = SIZE;
		native = cast canvas.getContext("webgl2");
		if (native == null) return;
		var seen = (values:Array<Dynamic>) -> for (i in 0...values.length) if (values[i] != null && values[i].byteLength != null) bytes += values[i].byteLength;
		for (name in ["texImage2D", "texSubImage2D", "texSubImage3D", "texImage3D"])
			js.Syntax.code("{0}[{1}] = (function(gl, was, seen) { return function() { seen(Array.from(arguments)); return was.apply(gl, arguments); }; })({0}, {0}[{1}], {2})",
				native, name, seen);
		GL.context = cast native;
		context = new GLRenderContext();
		painter = new Painter();
	}

	public function teardown():Void {
		if (tree != null) tree.dispose();
		if (context != null) context.dispose();
		GL.context = previous;
	}

	public function testNothingLooksDifferent():Void {
		if (!drawable()) return;
		var moved = 0, kinds = ["image", "cut", "section", "batch", "batches", "quads", "range", "tiles", "direct tiles", "tree tiles", "one by itself", "particles", "words", "all"];
		for (round in 0...kinds.length * 4) {
			seed = round * 7919 + 1;
			var kind = kinds[round % kinds.length], layers = Std.int(round / kinds.length) % 3;
			tree = plant(layers);
			for (i in 0...45) add("p" + i, i);
			var scene = scene(kind), before = PictureFixture.drawn(painter, context, scene, SIZE, SIZE);
			// All that isn't drawn goes, and the rest moves together
			for (i in 0...45) if (used.indexOf("p" + i) < 0) tree.evict("p" + i);
			var pages = tree.pageCount, places = [for (id in used) tree.getTexture(id).placementRevision], bad = 0;
			while (tree.tidy(1000, 2000)) if (PictureFixture.drawn(painter, context, scene, SIZE, SIZE) != before) bad++;
			Assert.equals(0, bad, 'With $kind and arrays of $layers, $bad frames differ');
			if (tree.pageCount < pages) moved++;
			// And when others come to where they were
			for (i in 0...20) add("q" + i, 100 + i);
			Assert.isTrue(before == PictureFixture.drawn(painter, context, scene, SIZE, SIZE), 'With $kind and arrays of $layers, the last frame differs');
			Assert.equals(GL.NO_ERROR, GL.getError());
			scene.dispose();
			while (fonts.length > 0) TextField.unregisterBitmapFont(fonts.pop());
			tree.dispose();
			tree = null;
		}
		Assert.isTrue(moved > 40, 'Pages went in $moved rounds');
	}

	/** A frame like the last one is drawn from what was kept of it: not when what is in it has moved. */
	public function testAKeptFrameIsDrawnAnew():Void {
		if (!drawable()) return;
		tree = plant(0);
		for (i in 0...10) add("p" + i, i);
		var stage = new Stage(SIZE, SIZE), image = new Image(tree.getTexture("p9"));
		stage.addChild(image);
		for (_ in 0...4) show(stage);
		Assert.isTrue(context.hasRetainedFrame(painterRevision()));
		var before = show(stage);
		Assert.isTrue(before.indexOf("ffffff") < 0);
		tree.evict("p4");
		while (tree.tidy()) {}
		Assert.equals(1, tree.pageCount);
		// Whatever is where it was drawn from before
		for (i in 0...9) add("q" + i, 40 + i);
		for (_ in 0...5) Assert.isTrue(before == show(stage));
		stage.dispose();
	}

	/** A page that comes or goes is one layer: the others are not sent again, and a picture that comes is itself. */
	public function testOnlyItsOwnLayerIsSent():Void {
		if (!drawable()) return;
		tree = plant(4);
		var scene = new Sprite(), layer = PAGE * PAGE * 4;
		for (i in 0...18) add("p" + i, i);
		for (i in 0...18) scene.addChild(place(new Image(tree.getTexture("p" + i))));
		PictureFixture.drawn(painter, context, scene, SIZE, SIZE);
		var family = tree.family, handle = context.textureArrayHandles.get(family);
		Assert.isTrue(handle != null);
		Assert.equals(4, family.layerCount);

		add("more", 20);
		scene.addChild(place(new Image(tree.getTexture("more"))));
		var sent = sentBy(scene);
		// All there is on the third page yet
		Assert.equals(18 * 18 * 4, sent);
		add("again", 21);
		scene.addChild(place(new Image(tree.getTexture("again"))));
		Assert.equals(18 * 18 * 4, sentBy(scene));
		Assert.equals(0, sentBy(scene));

		// The third page goes: nothing is sent for that
		while (scene.numChildren > 18) scene.removeChildAt(18).dispose();
		tree.evict("more");
		tree.evict("again");
		Assert.equals(2, tree.pageCount);
		Assert.equals(0, sentBy(scene));
		Assert.isTrue(handle == context.textureArrayHandles.get(family));

		// A fourth and a fifth, for which another array is made
		for (i in 0...27) {
			add("n" + i, 30 + i);
			scene.addChild(place(new Image(tree.getTexture("n" + i))));
		}
		Assert.equals(5, tree.pageCount);
		sent = sentBy(scene);
		Assert.isTrue(sent < 2.5 * layer, 'Three pages send $sent bytes');
		Assert.isTrue(handle == context.textureArrayHandles.get(family));
		Assert.isFalse(tree.getTexture("n26").data.arrayFamily == family);
		// Both arrays in one draw
		Assert.equals(1, painter.stats.drawCalls);

		// Its only page fits in the first when one of those goes
		for (i in 0...9) tree.evict("p" + i);
		while (scene.numChildren > 0) scene.removeChildAt(0);
		for (i in 9...18) scene.addChild(place(new Image(tree.getTexture("p" + i))));
		for (i in 0...27) scene.addChild(place(new Image(tree.getTexture("n" + i))));
		var other = tree.getTexture("n26").data.arrayFamily, before = PictureFixture.drawn(painter, context, scene, SIZE, SIZE);
		while (tree.tidy(1000, 1000)) Assert.isTrue(before == PictureFixture.drawn(painter, context, scene, SIZE, SIZE));
		Assert.isTrue(before == PictureFixture.drawn(painter, context, scene, SIZE, SIZE));
		Assert.isTrue(family == tree.getTexture("n26").data.arrayFamily);
		Assert.isTrue(context.textureArrayHandles.get(other) == null);
		Assert.equals(GL.NO_ERROR, GL.getError());
		scene.dispose();
	}

	/** A batch with pictures from several pages is drawn the same when it is in another batch, at its end or added at a place. */
	public function testABatchOfSeveralPagesInAnother():Void {
		if (!drawable()) return;
		tree = plant(0);
		for (i in 0...45) add("p" + i, i);
		for (round in 0...12) {
			seed = round * 31 + 5;
			used = [];
			var alone = new Sprite(), joined = new Sprite(), first = round % 3 == 0 ? null : quads(), many = batch(), outer = new MeshBatch(), last = new Image(any());
			last.x = 40;
			last.y = 30;
			many.y = 20;
			many.alpha = 0.5;
			Assert.isTrue(@:privateAccess many.activePacketCount > 1);
			if (first != null) {
				alone.addChild(first);
				outer.addMesh(first);
			}
			alone.addChild(many);
			alone.addChild(last);
			if (round % 2 == 0) outer.addMesh(many, many.transformationMatrix, many.alpha);
			else outer.addMeshAt(many, -1, -1, null, many.alpha);
			outer.addMesh(last, last.transformationMatrix);
			joined.addChild(outer);
			var expected = PictureFixture.drawn(painter, context, alone, SIZE, SIZE);
			Assert.isTrue(expected == PictureFixture.drawn(painter, context, joined, SIZE, SIZE), 'Round $round differs');
			alone.dispose();
			joined.dispose();
		}
	}

	/** Two contexts with one family, of which one draws seldom: each is told of all that it missed. */
	public function testALayerThatHadTwoPagesSince():Void {
		if (!drawable()) return;
		tree = plant(2);
		for (i in 0...10) add("p" + i, i);
		var first = new Sprite();
		for (i in 0...10) first.addChild(place(new Image(tree.getTexture("p" + i))));
		PictureFixture.drawn(painter, context, first, SIZE, SIZE);
		first.removeChildAt(9);
		tree.evict("p9");
		add("other", 50);
		tree.evict("other");
		add("last", 60);
		first.addChildAt(place(new Image(tree.getTexture("last"))), 9);
		var scene = new Sprite();
		scene.addChild(new Image(tree.getTexture("last")));
		var expected = PictureFixture.numbered(16, 16, null, 60), drawn = PictureFixture.drawn(painter, context, scene, 16, 16);
		Assert.equals([for (y in 0...16) [for (x in 0...16) {
			var c = expected.get(x, y);
			StringTools.hex((c & 0xFF) << 16 | (c & 0xFF00) | (c >> 16 & 0xFF), 6);
		}].join(" ")].join("\n"), drawn);
		scene.dispose();
		first.dispose();
	}

	/** A batch that is added to while some of what it is drawn with has been moved and the rest hasn't. */
	public function testAddedToBetweenTwoMoves():Void {
		if (!drawable()) return;
		for (cut in [false, true]) for (quads in [false, true]) {
			tree = plant(0);
			// Nine to a page
			for (i in 0...12) add("p" + i, i + 1);
			var ids = ["p9", "p10", "p11"], pictures = [for (id in ids) cut ? Texture.fromTexture(tree.getTexture(id), new Rectangle(4, 4, 8, 8)) : tree.getTexture(id)];
			var put = (batch:MeshBatch, picture:Texture, x:Float) -> {
				if (quads) {
					var material = new Material();
					material.texture = picture;
					batch.addTexturedQuad(material, x, 0);
				} else batch.addMesh(new Image(picture), new Matrix(1, 0, 0, 1, x, 0));
			};
			for (i in [3, 5, 7]) tree.evict("p" + i);
			var batches = [for (picture in pictures) {
				var batch = new MeshBatch();
				put(batch, picture, 0);
				batch;
			}];
			var hasMoved = (i:Int) -> tree.getTexture(ids[i]).placementRevision > 0, moved = -1, still = -1;
			while (moved < 0 && tree.tidy(1000, 600)) for (i in 0...3) if (hasMoved(i)) moved = i;
			for (i in 0...3) if (!hasMoved(i)) still = i;
			Assert.isTrue(moved >= 0 && still >= 0);
			put(batches[moved], pictures[still], 20);
			var scene = new Sprite(), apart = new Sprite();
			scene.addChild(batches[moved]);
			apart.addChild(new Image(pictures[moved]));
			apart.addChild(new Image(pictures[still])).x = 20;
			var expected = PictureFixture.drawn(painter, context, apart, SIZE, SIZE);
			Assert.isTrue(expected == PictureFixture.drawn(painter, context, scene, SIZE, SIZE), 'cut $cut, quads $quads');
			while (tree.tidy(1000, 600)) {}
			Assert.isTrue(expected == PictureFixture.drawn(painter, context, scene, SIZE, SIZE), 'cut $cut, quads $quads, at the end');
			scene.dispose();
			apart.dispose();
			tree.dispose();
			tree = null;
		}
	}

	var fonts:Array<String> = [];
	var used:Array<String>;

	/** Four of a kind of thing that draws a texture, or of all there are, each with pictures from any page. */
	function scene(kind:String):Sprite {
		used = [];
		var scene = new Sprite();
		for (_ in 0...4) {
			var add = (name:String, make:() -> DisplayObject) -> if (kind == name || kind == "all") scene.addChild(place(make()));
			add("image", () -> new Image(any()));
			// Cut from a cut one, which is mirrored
			add("cut", () -> new Image(Texture.fromTexture(Texture.fromTexture(any(), new Rectangle(1, 1, 14, 14), null, false, true), new Rectangle(2, 3, 8, 9))));
			add("section", () -> {
				var section = QuadSection.fromTexture(any());
				section.ratio = 0.6;
				section;
			});
			add("batch", batch);
			add("batches", () -> {
				var outer = new MeshBatch(), other = new Image(any());
				other.y = 20;
				outer.addMesh(batch());
				outer.addMesh(other, other.transformationMatrix);
				outer;
			});
			add("quads", quads);
			add("range", () -> {
				var copy = new MeshBatch();
				copy.addQuadRange(quads(), 1, 2, 5, 5);
				copy;
			});
			add("tiles", () -> tiles(SHARED, false));
			add("direct tiles", () -> tiles(DIRECT, false));
			add("tree tiles", () -> tiles(SHARED, true));
			add("one by itself", () -> {
				var batch = new MeshBatch(), image = new Image(below(2) == 0 ? any() : Texture.fromTexture(any(), new Rectangle(3, 2, 9, 10)));
				batch.addMesh(image);
				batch.batchable = false;
				batch;
			});
			add("particles", particles);
			add("words", words);
		}
		return scene;
	}

	function batch():MeshBatch {
		var batch = new MeshBatch();
		for (i in 0...5) {
			var image = new Image(any());
			image.x = i * 12;
			batch.addMesh(image, image.transformationMatrix);
			image.dispose();
		}
		return batch;
	}

	/** Of one to three pictures, which one move can put on several pages. */
	function particles():ParticleBatch {
		var pictures = [for (_ in 0...1 + below(3)) below(3) > 0 ? any() : Texture.fromTexture(any(), new Rectangle(3, 2, 9, 10))];
		var particles = new ParticleBatch(pictures[0], 6), quads = particles.quads;
		for (i in 1...pictures.length) particles.addTextureVariant(pictures[i]);
		particles.drawMode = below(2) == 0 ? AUTO : BATCHED;
		particles.batchable = below(3) > 0;
		for (i in 0...6) {
			quads.x[i] = 8 + i * 4;
			quads.y[i] = 8 + (i % 3) * 6;
			quads.rotation[i] = 0;
			quads.scaleX[i] = quads.scaleY[i] = 1;
			quads.red[i] = quads.green[i] = quads.blue[i] = quads.alpha[i] = 1;
			quads.frame[i] = i % pictures.length;
		}
		quads.count = 6;
		particles.setParticlesChanged();
		return particles;
	}

	/** In letters that are on one of the pictures. */
	function words():TextField {
		var letters = [for (i in 0...3) '<char id="${97 + i}" x="${1 + i * 5}" y="2" width="4" height="8" xoffset="0" yoffset="0" xadvance="5"/>'].join("");
		var name = "tidied letters " + fonts.length;
		TextField.registerBitmapFont(new BitmapFont(any(), '<font><info face="$name" size="8"/><common lineHeight="8" base="8"/><chars count="3">$letters</chars></font>'), name);
		fonts.push(name);
		var field = new TextField(40, 16, "abcab", new TextFormat(name, 8, 0xFFFFFF));
		field.batchable = below(2) == 0;
		return field;
	}

	function quads():MeshBatch {
		var batch = new MeshBatch(), material = new Material();
		material.texture = any();
		for (i in 0...4) batch.addTexturedQuad(material, i * 10, i * 3);
		return batch;
	}

	/** Two layers with three tiles, which the tileset has from the tree itself or as textures. */
	function tiles(mode:TileMapRenderMode, bound:Bool):TileMap {
		var tiles = new Tileset(), map = new TileMap(16, 16, 2, 2);
		map.renderMode = mode;
		if (bound) {
			var ids = ["p" + below(15), "p" + (15 + below(15)), "p" + (30 + below(15))];
			for (id in ids) use(id);
			tiles.bindTextureTreeEntries(tree, ids);
		} else for (id in 0...3) tiles.addTile(id, any());
		for (l in 0...2) {
			var layer = map.addLayer("layer" + l, tiles);
			for (y in 0...4) for (x in 0...4) if (below(3) > 0) layer.setTile(x, y, below(3), below(8));
		}
		return map;
	}

	function place(object:DisplayObject):DisplayObject {
		object.x = below(SIZE - 32);
		object.y = below(SIZE - 32);
		return object;
	}

	function any():Texture {
		var id = "p" + below(45);
		use(id);
		return tree.getTexture(id);
	}

	function use(id:String):Void if (used.indexOf(id) < 0) used.push(id);

	function add(id:String, number:Int):Void {
		var picture = PictureFixture.numbered(16, 16, null, number).texture();
		tree.addTexture(id, picture);
		picture.dispose();
	}

	function plant(layers:Int):TextureTree {
		var options = new TextureTreeOptions(PAGE, PAGE, 1, 1.0, "tidying", DynamicTextureAtlasBuildMode.CPU, layers > 0 ? ADVANCED : STANDARD);
		options.layersPerFamily = layers;
		options.tidySpareRoom = options.tidyRestSeconds = 0;
		var runtime:gx.runtime.GraphaxeRuntime = js.Syntax.code("{0}", {supportsTextureArrays: () -> context.supportsTextureArrays()});
		return new TextureTree(null, options, runtime);
	}

	function sentBy(scene:Sprite):Int {
		bytes = 0;
		PictureFixture.drawn(painter, context, scene, SIZE, SIZE);
		return bytes;
	}

	function painterRevision():Int return @:privateAccess painter.lastRenderedSceneRevision;

	/** What the stage looks like, drawn as a window draws it. */
	function show(stage:Stage):String {
		painter.render(stage, context, new Viewport(0, 0, SIZE, SIZE), new Matrix(), 0x204060, 1, true);
		var pixels = new js.lib.Uint8Array(SIZE * SIZE * 4);
		native.readPixels(0, 0, SIZE, SIZE, js.html.webgl.GL.RGBA, js.html.webgl.GL.UNSIGNED_BYTE, pixels);
		return [for (i in 0...SIZE * SIZE) StringTools.hex(pixels[i * 4] << 16 | pixels[i * 4 + 1] << 8 | pixels[i * 4 + 2], 6)].join(" ");
	}

	function drawable():Bool {
		if (context == null) Assert.pass();
		return context != null;
	}

	function below(n:Int):Int {
		seed = (seed * 1103515245 + 12345) & 0x7FFFFFFF;
		return (seed >> 8) % n;
	}
	#end
}
