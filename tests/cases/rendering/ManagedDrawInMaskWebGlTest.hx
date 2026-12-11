package cases.rendering;

import gx.display.BlendMode;
import gx.math.Matrix;
import gx.runtime.Viewport;
import gx.textures.RenderTexture;
import gx.textures.Texture;
import support.GlRig;
import utest.Assert;
import utest.Test;

/** Another renderer that draws while the shape of a mask is being drawn (`IGLManagedDrawContext`) leaves the rest of that shape as it was: none of it counted. */
class ManagedDrawInMaskWebGlTest extends Test {
	#if !vulkan
	static inline final SIZE = 16;

	public function testTheRestOfAMask():Void {
		var rig = GlRig.open(0, "webgl2", SIZE);
		if (rig == null) {
			Assert.pass();
			return;
		}
		for (alone in [false, true]) for (when in 0...4) {
			var context = rig.context, target = new RenderTexture(null, SIZE, SIZE, true, true, 1), said = '${alone ? "a mask by itself" : "one in others"}, handed over at $when';
			function handOver(at:Int) if (when == at) {
				context.beginManagedDraw();
				context.endManagedDraw();
			}
			function fill(x:Float, width:Float, color:Texture):Void
				context.drawTexturedQuad(new Matrix(1, 0, 0, 1, x, 0), width, SIZE, 1, BlendMode.NORMAL, color);
			function shape():Void {
				fill(1, 4, Texture.sharedWhitePixel());
				handOver(1);
				fill(8, 5, Texture.sharedWhitePixel());
			}
			context.beginFrame(new Viewport(0, 0, SIZE, SIZE), new Matrix(), 0, 1, true, target.renderTarget);
			handOver(0);
			if (alone) context.beginIsolatedMask() else context.beginMask();
			shape();
			if (alone) context.activateIsolatedMask() else context.activateMask();
			handOver(2);
			fill(0, SIZE, Texture.sharedWhitePixel());
			if (alone) context.endIsolatedMask() else {
				context.deactivateMask();
				shape();
				context.endMask();
			}
			handOver(3);
			context.endFrame();
			var capture = context.captureRenderTarget(target.renderTarget);
			Assert.equals(".####...#####...", [for (x in 0...SIZE) capture.getPixel32(x, 5) & 0xFFFFFF == 0 ? "." : "#"].join(""), said);
			capture.dispose();
			target.dispose();
		}
		Assert.equals(0, rig.error());
		rig.dispose();
	}
	#end
}
