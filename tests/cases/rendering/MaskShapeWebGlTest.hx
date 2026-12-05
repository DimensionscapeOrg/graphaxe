package cases.rendering;

import gx._internal.lime.rendering.GLRenderContext;
import gx.display.BlendMode;
import gx.display.CacheMode;
import gx.display.DisplayObject;
import gx.display.Image;
import gx.display.Quad;
import gx.display.RenderView;
import gx.display.Sprite;
import gx.math.Matrix;
import gx.math.Rectangle;
import gx.particles.ParticleBatch;
import gx.rendering.Painter;
import gx.GraphaxeConfig;
import gx.runtime.GraphaxeRuntime;
import gx.textures.Texture;
import gx.textures.TextureArrayFamily;
import gx.textures.TextureSmoothing;
import lime.graphics.opengl.GL;
import support.PictureFixture;
import utest.Assert;
import utest.Test;

/** What is masked shows where the mask has something, all of it and nothing else, whatever the mask is made of and however many draws that takes. */
@:access(lime.graphics.opengl.GL)
class MaskShapeWebGlTest extends Test {
	#if (js && html5)
	static inline final SIZE = 64;

	var previous:lime.graphics.WebGLRenderContext;
	var context:GLRenderContext;
	var painter:Painter;
	var runtime:GraphaxeRuntime;
	/** What a shape changes about itself before each frame. **/
	var changes:Array<() -> Void> = [];
	var pictures:Array<Texture>;

	public function setup():Void {
		previous = GL.context;
	}

	public function teardown():Void {
		GL.context = previous;
	}

	public function testInWebGl2():Void check("webgl2");

	public function testInWebGl1():Void check("webgl");

	function check(api:String):Void {
		var canvas = js.Browser.document.createCanvasElement();
		canvas.width = canvas.height = SIZE;
		var native:Dynamic = canvas.getContext(api, {stencil: true, preserveDrawingBuffer: true});
		if (native == null) {
			Assert.pass();
			return;
		}
		GL.context = cast native;
		context = new GLRenderContext();
		runtime = new GraphaxeRuntime(new GraphaxeConfig(SIZE, SIZE), () -> new Sprite(), context);
		painter = new Painter();
		// Clear round the edge, which shows a mask that takes whole rectangles. The last four are in two arrays
		pictures = [for (i in 0...44) PictureFixture.numbered(8, 8, new Rectangle(1, 1, 5, 6), i % 5 + 1).texture()];
		var families = [for (i in 0...2) new TextureArrayFamily("shape " + i)];
		for (i in 0...4) families[i >> 1].addTexture(pictures[40 + i]);

		var shapes = [
			"a picture" => () -> pieces([0]),
			"a picture of an array" => () -> pieces([40]),
			"pictures of two textures" => () -> pieces([0, 1]),
			"pictures of an array" => () -> pieces([40, 41]),
			"pictures of two arrays" => () -> pieces([40, 42]),
			"a picture and one of an array" => () -> pieces([0, 40]),
			"one of an array and a picture" => () -> pieces([40, 0]),
			"a turned quad and pictures" => () -> {
				var all = pieces([0, 1, 40, 43]), quad = new Quad(9, 9);
				quad.x = 40;
				quad.y = 30;
				quad.rotation = 0.4;
				all.addChildAt(quad, 0);
				all;
			},
			"pictures of forty textures" => () -> pieces([for (i in 0...40) i]),
			"pictures one over another" => () -> pieces([0, 40, 1, 41, 2, 42], 3),
			"one that is added among others" => () -> {
				var all = pieces([0, 1, 2, 40]);
				all.getChildAt(1).blendMode = BlendMode.ADD;
				all;
			},
			"particles and pictures" => () -> {
				var all = pieces([0, 1]), cloud = new ParticleBatch(pictures[2], 4);
				cloud.addTextureVariant(pictures[3]);
				for (i in 0...4) {
					cloud.quads.x[i] = 10 + i * 12;
					cloud.quads.y[i] = 40;
					cloud.quads.scaleX[i] = cloud.quads.scaleY[i] = 1;
					cloud.quads.red[i] = cloud.quads.green[i] = cloud.quads.blue[i] = cloud.quads.alpha[i] = 1;
					cloud.quads.frame[i] = i % 2;
				}
				cloud.quads.count = 4;
				cloud.setParticlesChanged();
				all.addChildAt(cloud, 1);
				all;
			},
			"something cached, then pictures" => () -> cached(0, false),
			"pictures, with something cached among them" => () -> cached(1, false),
			"pictures, then something cached" => () -> cached(3, false),
			"something cached that changes, among pictures" => () -> cached(1, true),
			"something cached with a mask of its own, among pictures" => () -> {
				var all = cached(1, true), box:Sprite = cast all.getChildAt(1), hidden = pieces([3, 42, 4]), cut = pieces([0, 40]);
				hidden.y = 10;
				hidden.addChild(cut);
				hidden.mask = cut;
				box.addChild(hidden);
				all;
			},
			"a view that draws itself, among pictures" => () -> {
				var all = pieces([0, 1, 2]), view = new RenderView(12, 9, _ -> {});
				view.clearColor = 0xFFFFFF;
				view.clearAlpha = 1;
				view.x = 30;
				view.y = 30;
				all.addChildAt(view, 1);
				// As before a frame of an app
				changes.push(view.invalidate);
				changes.push(view.sync);
				all;
			}
		];
		for (name => make in shapes) for (nested in [false, true]) for (several in [false, true]) {
			var alone = new Sprite();
			alone.addChild(make());
			var shape = drawn(alone, native), some = 0;
			alone.dispose();
			changes = [];
			for (i in 0...SIZE * SIZE) if (shape[i * 4 + 3] != 0) some++;
			Assert.isTrue(some > 0, name);

			var scene = new Sprite(), masked = new Sprite(), mask = make(), after = new Quad(SIZE, 3, 0xFF0000);
			masked.addChild(new Quad(SIZE, SIZE, 0x00FF00));
			// Drawn from two textures, and green too
			if (several) for (i in 0...2) {
				var picture = sharp(pictures[i]);
				picture.color = 0x00FF00;
				masked.addChild(picture);
			}
			masked.addChild(mask);
			masked.mask = mask;
			if (nested) {
				var outer = new Sprite(), all = new Quad(200, 200);
				all.rotation = 0.5;
				all.x = 20;
				all.y = -90;
				outer.addChild(masked);
				outer.addChild(all);
				outer.mask = all;
				scene.addChild(outer);
			} else scene.addChild(masked);
			after.y = SIZE - 3;
			scene.addChild(after);
			// The first frame makes the shaders and the arrays
			for (frame in 0...2) {
				var got = drawn(scene, native), missing = 0, extra = 0, cut = 0;
				for (y in 0...SIZE) for (x in 0...SIZE) {
					var at = (y * SIZE + x) * 4;
					// Read from the bottom up
					if (y < 3) {
						if (got[at] != 255) cut++;
					} else if (shape[at + 3] == 0) {
						if (got[at] != 0 || got[at + 1] != 0 || got[at + 2] != 0) extra++;
					} else if (got[at] != 0 || got[at + 1] == 0 || got[at + 2] != 0) missing++; // All that is masked is green
				}
				Assert.equals("0 0 0", '$missing $extra $cut', '$api: $name, ${nested ? "in another mask" : "alone"}, several $several, frame $frame: missing $missing, too much $extra, cut $cut');
			}
			scene.dispose();
			changes = [];
		}

		for (family in families) family.dispose();
		for (picture in pictures) picture.dispose();
		runtime.dispose();
	}

	function pieces(of:Array<Int>, step:Int = 8):Sprite {
		var sprite = new Sprite();
		for (i in 0...of.length) {
			var picture = sharp(pictures[of[i]]);
			picture.x = 2 + i % 7 * step;
			picture.y = 2 + Std.int(i / 7) * 9;
			sprite.addChild(picture);
		}
		return sprite;
	}

	/** Three pictures, and as number `at` among them two that are drawn into a texture of their own first. **/
	function cached(at:Int, changing:Bool):Sprite {
		var all = pieces([0, 1, 40]), box = pieces([2, 41]), first:Image = cast box.getChildAt(0);
		box.y = 20;
		box.cacheMode = CacheMode.SOURCE;
		all.addChildAt(box, at);
		if (changing) changes.push(() -> first.color = first.color == 0xFFFFFF ? 0xEEEEEE : 0xFFFFFF);
		return all;
	}

	static function sharp(texture:Texture):Image {
		var image = new Image(texture);
		image.textureSmoothing = TextureSmoothing.NONE;
		return image;
	}

	function drawn(scene:Sprite, native:Dynamic):js.lib.Uint8Array {
		runtime.stage.addChild(scene);
		for (change in changes) change();
		painter.renderToTarget(scene, context, null, SIZE, SIZE, new Matrix(), 1, 0, 0, true);
		var bytes = new js.lib.Uint8Array(SIZE * SIZE * 4);
		native.readPixels(0, 0, SIZE, SIZE, js.html.webgl.GL.RGBA, js.html.webgl.GL.UNSIGNED_BYTE, bytes);
		return bytes;
	}
	#end
}
