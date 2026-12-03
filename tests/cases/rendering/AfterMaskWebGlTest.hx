package cases.rendering;

import gx._internal.lime.rendering.GLRenderContext;
import gx.display.BlendMode;
import gx.display.DisplayObject;
import gx.display.Image;
import gx.display.Quad;
import gx.display.Sprite;
import gx.math.Matrix;
import gx.rendering.Painter;
import gx.textures.Texture;
import gx.textures.TextureArrayFamily;
import lime.graphics.opengl.GL;
import support.PictureFixture;
import utest.Assert;
import utest.Test;

/** What is drawn after something masked looks as it does without it, whichever shader the mask was last drawn with. */
@:access(lime.graphics.opengl.GL)
class AfterMaskWebGlTest extends Test {
	#if (js && html5)
	static inline final SIZE = 48;

	var previous:lime.graphics.WebGLRenderContext;
	var context:GLRenderContext;
	var painter:Painter;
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
		painter = new Painter();
		pictures = [for (i in 0...4) PictureFixture.numbered(8, 6, null, i + 1).texture()];
		var family = new TextureArrayFamily("after a mask");
		family.addTexture(pictures[2]);
		family.addTexture(pictures[3]);

		var turned = () -> {
			var mask = new Quad(12, 12);
			mask.rotation = 0.4;
			(mask : DisplayObject);
		};
		var masks = [
			"a turned quad" => turned,
			"a picture" => () -> row([0]),
			"a picture in an array" => () -> row([2]),
			"pictures of two textures" => () -> row([1, 0])
		];
		var insides = [
			"a quad" => () -> (new Quad(16, 16, 0x00FF00) : DisplayObject),
			"a picture" => () -> row([0]),
			"a picture in an array" => () -> row([3]),
			"pictures of two textures" => () -> row([1, 0])
		];
		var afters = [
			"a quad" => () -> (new Quad(12, 6, 0x4465A3) : DisplayObject),
			"a picture" => () -> row([0]),
			"two of a picture" => () -> row([0, 0]),
			"pictures of two textures" => () -> row([0, 1]),
			"pictures of an array" => () -> row([2, 3])
		];
		for (blend in [BlendMode.NORMAL, BlendMode.ADD]) for (after => makeAfter in afters) {
			var alone = new Sprite();
			alone.addChild(below(makeAfter(), blend));
			var expected = drawn(alone, native), shown = [for (i in 0...expected.length) if (expected[i] != 0) i];
			alone.dispose();
			Assert.isTrue(shown.length > 0);
			for (mask => makeMask in masks) for (inside => makeInside in insides) {
				var scene = new Sprite(), masked = new Sprite(), shape = makeMask();
				masked.addChild(makeInside());
				masked.addChild(shape);
				masked.mask = shape;
				scene.addChild(masked);
				scene.addChild(below(makeAfter(), blend));
				// The first frame makes the shaders and the arrays
				for (frame in 0...2) {
					var got = drawn(scene, native), wrong = 0;
					for (i in shown) if (got[i] != expected[i]) wrong++;
					Assert.equals(0, wrong, '$api: $after as ${blend} after $inside masked by $mask, frame $frame');
				}
				scene.dispose();
			}
		}

		family.dispose();
		for (picture in pictures) picture.dispose();
		context.dispose();
	}

	/** Out of reach of what is masked. */
	function below(object:DisplayObject, blend:BlendMode):DisplayObject {
		object.x = 20;
		object.y = 30;
		object.blendMode = blend;
		if (Std.isOfType(object, Sprite)) for (i in 0...(cast object : Sprite).numChildren) (cast object : Sprite).getChildAt(i).blendMode = blend;
		return object;
	}

	function row(of:Array<Int>):DisplayObject {
		var sprite = new Sprite();
		for (i in 0...of.length) sprite.addChild(new Image(pictures[of[i]])).x = i * 9;
		return sprite;
	}

	function drawn(scene:Sprite, native:Dynamic):js.lib.Uint8Array {
		painter.renderToTarget(scene, context, null, SIZE, SIZE, new Matrix(), 1, 0, 1, true);
		var bytes = new js.lib.Uint8Array(SIZE * SIZE * 4);
		native.readPixels(0, 0, SIZE, SIZE, js.html.webgl.GL.RGBA, js.html.webgl.GL.UNSIGNED_BYTE, bytes);
		for (i in 0...SIZE * SIZE) bytes[i * 4 + 3] = 0;
		return bytes;
	}
	#end
}
