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

	public function testMoreTexturesThanADrawTakes():Void {
		if (!drawable()) return;
		var slots = context.getMaxBatchTextureSlots();
		expect("frame_end 1", [for (_ in 0...slots) image(picture())]);
		expect("frame_end 1, texture_slot_capacity 1", [for (_ in 0...slots + 1) image(picture())]);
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
