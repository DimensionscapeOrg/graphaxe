package cases.rendering;

import gx.GraphaxeConfig;
import gx._internal.lime.rendering.GLRenderContext;
import gx.display.Sprite;
import gx.math.Matrix;
import gx.particles.ParticleBatch;
import gx.particles.ParticleEmitterDrawMode;
import gx.rendering.Painter;
import gx.runtime.GraphaxeRuntime;
import gx.runtime.Viewport;
import lime.graphics.opengl.GL;
import support.PictureFixture;
import utest.Assert;
import utest.Test;

/** Particles are there from the first frame on, whichever way they are drawn. */
@:access(lime.graphics.opengl.GL)
class ParticlePathsWebGlTest extends Test {
	#if (js && html5)
	static inline final SIZE = 64;

	public function testDrawnTheSameEitherWay():Void {
		var previous = GL.context, previousRuntime = GraphaxeRuntime.current;
		for (api in ["webgl2", "webgl"]) {
			var canvas = js.Browser.document.createCanvasElement();
			canvas.width = canvas.height = SIZE;
			var native:Dynamic = canvas.getContext(api, {preserveDrawingBuffer: true});
			if (native == null) continue;
			GL.context = cast native;
			var context = new GLRenderContext(), painter = new Painter(), runtime = new GraphaxeRuntime(new GraphaxeConfig(SIZE, SIZE), () -> new Sprite(), context);
			for (pictures in 1...3) for (turned in [false, true]) for (batchable in [true, false]) {
				var textures = [for (i in 0...pictures) PictureFixture.numbered(10, 10, null, i + 1).texture()], frames = [];
				for (mode in [ParticleEmitterDrawMode.BATCHED, ParticleEmitterDrawMode.AUTO]) {
					var box = new Sprite(), particles = new ParticleBatch(textures[0], 4), quads = particles.quads;
					if (turned) box.rotationY = 0.2;
					box.addChild(particles);
					runtime.stage.addChild(box);
					for (i in 1...pictures) particles.addTextureVariant(textures[i]);
					particles.drawMode = mode;
					particles.batchable = batchable;
					for (i in 0...4) {
						quads.x[i] = 10 + i * 12;
						quads.y[i] = 20;
						quads.rotation[i] = 0;
						quads.scaleX[i] = quads.scaleY[i] = quads.red[i] = quads.green[i] = quads.blue[i] = quads.alpha[i] = 1;
						quads.frame[i] = i % pictures;
					}
					quads.count = 4;
					particles.setParticlesChanged();
					for (_ in 0...2) {
						painter.render(runtime.stage, context, new Viewport(0, 0, SIZE, SIZE), new Matrix(), 0, 1, true, false);
						var pixels = new js.lib.Uint8Array(SIZE * SIZE * 4);
						native.readPixels(0, 0, SIZE, SIZE, GL.RGBA, GL.UNSIGNED_BYTE, pixels);
						frames.push(pixels);
					}
					box.dispose();
				}
				var lit = 0;
				for (i in 0...SIZE * SIZE) if (frames[0][i * 4 + 1] > 0) lit++;
				Assert.isTrue(lit > 300, '$lit pixels');
				for (frame in 1...frames.length) {
					var wrong = 0;
					for (i in 0...frames[0].length) if (Math.abs(frames[0][i] - frames[frame][i]) > 1) wrong++;
					Assert.equals(0, wrong, '$api, $pictures pictures, turned $turned, batchable $batchable: ${frame < 2 ? "batched" : "auto"} frame ${frame % 2}');
				}
				for (texture in textures) texture.dispose();
			}
			runtime.dispose();
		}
		@:privateAccess GraphaxeRuntime.__setCurrentRuntime(previousRuntime);
		GL.context = previous;
	}
	#end
}
