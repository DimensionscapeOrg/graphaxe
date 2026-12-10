package cases.rendering;

#if (js && html5)
import gx.display.BlendMode;
import gx.display.Quad;
import gx.display.Sprite;
import js.html.webgl.RenderingContext;
import support.GlRig;
#end
import utest.Assert;
import utest.Test;

/** On a page the canvas may be seen through. Where ERASE cut a hole in it, what is added later covers the page as far as its alpha goes. */
class HoleInTheWindowWebGlTest extends Test {
	#if (js && html5)
	static inline final SIZE = 16;
	#end

	public function testWhatIsAddedOverAHole():Void {
		#if (js && html5)
		for (api in ["webgl", "webgl2"]) {
			var rig = GlRig.open(0, api, SIZE);
			if (rig == null) continue;
			var scene = new Sprite();
			function put(x:Int, width:Int, color:Int, alpha:Float, blend:BlendMode):Void {
				var quad = new Quad(width, SIZE, color);
				quad.x = x;
				quad.alpha = alpha;
				quad.blendMode = blend;
				scene.addChild(quad);
			}
			put(0, SIZE, 0x406080, 1, BlendMode.NORMAL);
			put(4, 8, 0xFFFFFF, 1, BlendMode.ERASE);
			put(0, 8, 0xFF8040, 0.5, BlendMode.ADD);
			put(10, 4, 0x808080, 1, BlendMode.NORMAL);
			rig.runtime.stage.addChild(scene);
			// The second frame begins with the blend that the first ended with
			for (frame in 0...2) {
				rig.drawScreen();
				var gl:RenderingContext = @:privateAccess rig.native, bytes = new js.lib.Uint8Array(SIZE * 4);
				gl.readPixels(0, 5, SIZE, 1, RenderingContext.RGBA, RenderingContext.UNSIGNED_BYTE, bytes);
				var alphas = [for (x in 0...SIZE) bytes[x * 4 + 3]];
				for (x in 0...SIZE) {
					var wanted = x < 4 || x >= 10 ? 255 : x < 8 ? 128 : 0;
					Assert.isTrue(Math.abs(alphas[x] - wanted) <= 1, '$api, frame $frame: at $x the alpha is ${alphas[x]}, not $wanted');
				}
			}
			scene.dispose();
			rig.dispose();
		}
		#end
		Assert.pass();
	}
}
