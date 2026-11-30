package cases.rendering;

import gx._internal.lime.rendering.GLRenderContext;
import gx.display.BlendMode;
import gx.display.DisplayObject;
import gx.display.Image;
import gx.display.MeshBatch;
import gx.display.Quad;
import gx.display.Sprite;
import gx.display.TileMap;
import gx.display.TileMapRenderMode;
import gx.math.Matrix;
import gx.math.Rectangle;
import gx.rendering.BatchEndReason;
import gx.rendering.BatchEnds;
import gx.rendering.Painter;
import gx.textures.Texture;
import gx.textures.TextureArrayFamily;
import gx.textures.TextureSmoothing;
import gx.textures.Tileset;
import lime.graphics.opengl.GL;
import support.PictureFixture;
import utest.Assert;
import utest.Test;

/** Each frame says why its batches ended. */
@:access(lime.graphics.opengl.GL)
class BatchEndsWebGlTest extends Test {
	public function testCountsAddUp():Void {
		var ends = new BatchEnds(), more = new BatchEnds();
		Assert.equals("", ends.toString());
		ends.add(BatchEndReason.FRAME_END);
		ends.add(BatchEndReason.CLIP_RECT, 2);
		more.add(BatchEndReason.BLEND_MODE, 3);
		more.add(BatchEndReason.CLIP_RECT, 2);
		ends.addFrom(more);
		Assert.equals("clip_rect 4, blend_mode 3, frame_end 1", ends.toString());
		Assert.equals(8, ends.total);
		Assert.equals(4, ends.count(BatchEndReason.CLIP_RECT));
		Assert.equals(0, ends.count(BatchEndReason.VIDEO));
		Assert.isTrue(ends.reasons()[0] == BatchEndReason.CLIP_RECT);
		ends.reset();
		Assert.equals("", ends.toString());
		Assert.equals(0, ends.total);
	}

	#if (js && html5)
	static inline final SIZE = 48;

	var previous:lime.graphics.WebGLRenderContext;
	var context:Null<GLRenderContext>;
	var painter:Painter;
	var pictures:Array<Texture>;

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
	}

	public function teardown():Void {
		for (picture in pictures) picture.dispose();
		if (context != null) context.dispose();
		GL.context = previous;
	}

	public function testEachReasonIsNamed():Void {
		if (!drawable()) return;
		expect("frame_end 1", [quad(), quad(), quad()]);
		// One thing before the change and one after are sent on their own; two at a time are a batch. Both say why
		expect("blend_mode 1, frame_end 1", [quad(), quad(BlendMode.MULTIPLY)]);
		expect("blend_mode 2, frame_end 1", [quad(), quad(), quad(BlendMode.MULTIPLY), quad(BlendMode.MULTIPLY), quad(), quad()]);

		var sheet = picture();
		expect("frame_end 1, sampling 1", [image(sheet, TextureSmoothing.NONE), image(sheet, TextureSmoothing.BILINEAR)]);
		expect("frame_end 1, sampling 1", [image(sheet, TextureSmoothing.NONE), image(sheet, TextureSmoothing.NONE), image(sheet, TextureSmoothing.BILINEAR)]);

		var clipped = new Sprite();
		clipped.addChild(quad());
		clipped.clipRect = new Rectangle(0, 0, 4, 4);
		expect("clip_rect 2, frame_end 1", [quad(), clipped, quad()]);

		var filtered = quad();
		filtered.rotation = 0.4;
		var masked = new Sprite(), mask = quad();
		masked.addChild(filtered);
		masked.addChild(mask);
		mask.rotation = 0.5;
		masked.mask = mask;
		draw([quad(), masked, quad()]);
		Assert.isTrue(painter.stats.batchEnds.count(BatchEndReason.MASK_STATE) > 0, painter.stats.batchEnds.toString());
		Assert.equals(1, painter.stats.batchEnds.count(BatchEndReason.FRAME_END));
	}

	/** What draws itself is counted too, so that a high number of draws is never without a reason. */
	public function testATileMapByItselfIsCounted():Void {
		if (!drawable()) return;
		var make = (mode:TileMapRenderMode) -> {
			var map = new TileMap(8, 6, 2, 2);
			map.renderMode = mode;
			for (name in ["ground", "over it"]) {
				var tiles = new Tileset();
				tiles.addTile(1, picture());
				var layer = map.addLayer(name, tiles);
				for (y in 0...8) for (x in 0...6) layer.setTile(x, y, 1);
			}
			return map;
		};
		draw([quad(), make(TileMapRenderMode.DIRECT), quad()]);
		var ends = painter.stats.batchEnds;
		// Three by four chunks on each of two layers, and what was before them
		Assert.equals("tile_map 25, frame_end 1", ends.toString());
		Assert.equals(painter.stats.drawCalls, ends.total);
		expect("frame_end 1", [quad(), make(TileMapRenderMode.SHARED), quad()]);

		var still = new MeshBatch();
		still.addMesh(quad());
		still.batchable = false;
		expect("standalone_mesh_batch 2, frame_end 1", [quad(), still, quad()]);
	}

	#if telemetry
	/** The list of draws names the map, its texture and how much each draw holds. */
	public function testATileMapsDrawsAreListed():Void {
		if (!drawable()) return;
		var map = new TileMap(8, 6, 2, 2), tiles = new Tileset();
		map.name = "ground";
		map.renderMode = TileMapRenderMode.DIRECT;
		tiles.addTile(1, picture());
		var layer = map.addLayer("grass", tiles);
		for (y in 0...8) for (x in 0...6) layer.setTile(x, y, 1);
		painter.setTelemetryDetailCapture(true);
		draw([quad(), map, quad()]);
		var groups = [for (group in painter.stats.batchGroups) if (group.kind == "tile_map") group];
		Assert.equals(painter.stats.drawCalls, painter.stats.batchGroups.length);
		Assert.equals(12, groups.length);
		for (group in groups) {
			Assert.equals(4, group.quadCount);
			Assert.equals(1, group.textureItems.length);
			Assert.isTrue(haxe.Json.stringify(group.toDynamic()).indexOf("ground") >= 0);
		}
	}
	#end

	public function testMoreTexturesThanADrawTakes():Void {
		if (!drawable()) return;
		var slots = context.getMaxBatchTextureSlots();
		expect("frame_end 1", [for (_ in 0...slots) image(picture())]);
		expect("frame_end 1, texture_slot_capacity 1", [for (_ in 0...slots + 1) image(picture())]);
	}

	/** What has pictures from several arrays joins what has them from one, and looks as it does without arrays. */
	public function testWhatHasSeveralArraysJoinsWhatHasOne():Void {
		if (!drawable()) return;
		if (!context.supportsTextureArrays()) {
			Assert.pass();
			return;
		}
		var plain = [for (i in 0...7) PictureFixture.numbered(8, 6, null, i).texture()], inArrays = [for (i in 0...7) PictureFixture.numbered(8, 6, null, i).texture()];
		var families = [for (i in 0...3) new TextureArrayFamily("of several " + i)];
		for (i in 0...7) families[i % 3].addTexture(inArrays[i]);
		var orders = [
			[[0], [3, 1]], [[0], [1, 2]], [[0], [3], [6, 1]], [[0], [3], [1, 2, 0]], [[0, 3], [4, 6]], [[1], [0, 2], [5]], [[0, 1], [3], [5, 4]], [[2], [5], [0, 3]], [[0, 1, 2], [3], [4, 5]],
			[[0, 3], [1]], [[0, 3], [1], [5]], [[1, 4], [0, 3]], [[0, 3], [1, 4], [2]]
		];
		for (order in orders) {
			var make = (textures:Array<Texture>) -> [for (at in 0...order.length) {
				var group = order[at], batch = new MeshBatch();
				for (i in 0...group.length) {
					var one = image(textures[group[i]]);
					one.x = at * 12 + i * 5;
					one.y = at * 5 + i * 7;
					batch.addMesh(one, one.transformationMatrix);
					one.dispose();
				}
				(batch : DisplayObject);
			}];
			var drawn = (textures:Array<Texture>) -> {
				var scene = new Sprite();
				for (object in make(textures)) scene.addChild(object);
				var got = PictureFixture.drawn(painter, context, scene, SIZE, SIZE);
				scene.dispose();
				got;
			};
			var expected = drawn(plain);
			Assert.isTrue(expected == drawn(inArrays), 'Order $order looks different');
			Assert.equals("frame_end 1", painter.stats.batchEnds.toString(), 'Order $order');
		}
		// Plain quads are drawn with a white pixel, which can be in an array too
		var white = new TextureArrayFamily("white"), among = (textures:Array<Texture>) -> {
			var boxes = new Sprite();
			for (i in 0...4) {
				var one = image(textures[i]), box = quad();
				one.x = i * 9;
				box.x = i * 9 + 4;
				box.y = 3;
				boxes.addChild(one);
				boxes.addChild(box);
			}
			var got = PictureFixture.drawn(painter, context, boxes, SIZE, SIZE);
			boxes.dispose();
			got;
		};
		var expected = among(plain);
		Assert.isTrue(expected == among(inArrays));
		Assert.equals(8, painter.stats.batchEnds.total);
		white.addTexture(Texture.sharedWhitePixel());
		Assert.isTrue(expected == among(inArrays));
		Assert.equals("frame_end 1", painter.stats.batchEnds.toString());
		white.dispose();
		Assert.isTrue(expected == among(plain));
		Assert.equals("frame_end 1", painter.stats.batchEnds.toString());

		// The same picture sampled another way can't
		var smooth = new MeshBatch();
		for (i in [3, 1]) smooth.addMesh(image(inArrays[i], TextureSmoothing.BILINEAR));
		expect("frame_end 1, texture_array_family 1", [image(inArrays[0]), image(inArrays[3]), smooth]);
		for (texture in plain.concat(inArrays)) texture.dispose();
	}

	/** In the window, what glows shares a draw with what doesn't, and looks as it does drawn apart. */
	public function testGlowsShareADrawInTheWindow():Void {
		if (!drawable()) return;
		var sheet = picture(), soft = PictureFixture.numbered(8, 6);
		for (i in 0...soft.width * soft.height) soft.pixels.set(i * 4 + 3, i * 5);
		var glow = soft.texture(), seed = 7;
		pictures.push(glow);
		var below = (n:Int) -> {
			seed = (seed * 1103515245 + 12345) & 0x7FFFFFFF;
			return (seed >> 8) % n;
		};
		for (round in 0...40) {
			var scene = new Sprite();
			for (_ in 0...12) {
				var made:DisplayObject = switch below(3) {
					case 0: new Quad(4 + below(20), 4 + below(20), below(0xFFFFFF));
					case 1: image(sheet);
					case _: image(glow);
				}
				made.x = below(SIZE) - 4;
				made.y = below(SIZE) - 4;
				made.alpha = (1 + below(10)) / 10;
				if (below(2) == 0) made.blendMode = BlendMode.ADD;
				scene.addChild(made);
			}
			// Over a background that isn't opaque each is blended its own way
			var apart = inWindow(scene, 0), draws = painter.stats.drawCalls;
			Assert.equals(apart, inWindow(scene, 1), 'scene $round');
			Assert.equals("frame_end 1", painter.stats.batchEnds.toString());
			Assert.isTrue(draws > 1);
			Assert.isTrue(~/[1-9]/.match(apart));
			// So it is in a texture, where what is behind it can matter later
			PictureFixture.drawn(painter, context, scene, SIZE, SIZE);
			Assert.equals(draws, painter.stats.drawCalls);
			scene.dispose();
		}
	}

	function inWindow(scene:Sprite, clearAlpha:Float):String {
		painter.renderToTarget(scene, context, null, SIZE, SIZE, new Matrix(), 1, 0, clearAlpha, true);
		var bytes = new js.lib.Uint8Array(SIZE * SIZE * 4), native:js.html.webgl.WebGL2RenderingContext = cast GL.context;
		native.readPixels(0, 0, SIZE, SIZE, js.html.webgl.GL.RGBA, js.html.webgl.GL.UNSIGNED_BYTE, bytes);
		return [for (i in 0...SIZE * SIZE) bytes[i * 4] + " " + bytes[i * 4 + 1] + " " + bytes[i * 4 + 2]].join(",");
	}

	function expect(ends:String, objects:Array<DisplayObject>, ?pos:haxe.PosInfos):Void {
		draw(objects);
		Assert.equals(ends, painter.stats.batchEnds.toString(), null, pos);
		// Each is a draw call, and there are no others
		Assert.equals(painter.stats.drawCalls, painter.stats.batchEnds.total, null, pos);
	}

	function draw(objects:Array<DisplayObject>):Void {
		var scene = new Sprite();
		for (object in objects) scene.addChild(object);
		PictureFixture.drawn(painter, context, scene, SIZE, SIZE);
		scene.dispose();
	}

	function quad(?blend:BlendMode):Quad {
		var made = new Quad(8, 8, 0x336699);
		if (blend != null) made.blendMode = blend;
		return made;
	}

	function picture():Texture {
		var made = PictureFixture.numbered(8, 6).texture();
		pictures.push(made);
		return made;
	}

	function image(texture:Texture, smoothing = TextureSmoothing.NONE):Image {
		var made = new Image(texture);
		made.textureSmoothing = smoothing;
		return made;
	}

	function drawable():Bool {
		if (context == null) Assert.pass();
		return context != null;
	}
	#end
}
