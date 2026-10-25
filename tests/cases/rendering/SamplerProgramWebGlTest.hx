package cases.rendering;

import gx._internal.lime.rendering.GLRenderContext;
import gx.display.Image;
import gx.display.Sprite;
import gx.math.Matrix;
import gx.rendering.BatchShaderVariant;
import gx.rendering.Painter;
import gx.textures.RenderTexture;
import gx.textures.Texture;
import gx.textures.TextureArrayFamily;
import gx.textures.TextureOptions;
import lime.graphics.opengl.GL;
import utest.Assert;
import utest.Test;

@:access(lime.graphics.opengl.GL)
@:access(gx._internal.lime.rendering.GLRenderContext)
class SamplerProgramWebGlTest extends Test
{
	public function testCompatibleSamplerProgramsPreserveWebGlPixelsAndState():Void
	{
		#if (js && html5)
		for (api in ["webgl", "webgl2"])
		{
			var canvas = js.Browser.document.createCanvasElement(); canvas.width = 80; canvas.height = 20;
			var native:Dynamic = canvas.getContext(api);
			if (native == null) { trace("Skipping sampler capacity: " + api + " unavailable"); Assert.pass(); continue; }
			var previous = GL.context; GL.context = cast native;
			var context = new GLRenderContext(), painter = new Painter();
			var target = new RenderTexture(null, 80, 20, true, true, 1);
			var sources:Array<Texture> = [], families:Array<TextureArrayFamily> = [], roots:Array<Sprite> = [];
			function cleanup():Void
			{
				for (root in roots) root.dispose(); target.dispose();
				for (texture in sources) texture.dispose(); for (family in families) family.dispose();
				context.dispose(); GL.context = previous;
			}
			try
			{
				var limit = context.getMaxBatchTextureSlots();
				if (limit < 4) { trace("Skipping sampler capacity: fewer than four slots"); cleanup(); Assert.pass(); continue; }
				context.maxBatchTextureSlots = 4;
				for (arrayMode in [false, true])
				{
					if (arrayMode && !context.supportsTextureArrays()) continue;
					var variant = new BatchShaderVariant(arrayMode ? MULTI_ARRAY_SAMPLER : MULTI_SAMPLER, 3);
					Assert.isTrue(context.prepareBatchShader(variant));
					Assert.isTrue(context.isBatchShaderReady(new BatchShaderVariant(variant.mode, 4)));
					Assert.isFalse(context.isBatchShaderReady(new BatchShaderVariant(variant.mode, 5)));
					var handle = arrayMode ? context.multiArraySamplerPrograms.get(4) : context.multiSamplerPrograms.get(4);
					var textures:Array<Texture> = [];
					for (i in 0...4)
					{
						var texture = Texture.fromColor(12, 12, 0x234567 + i * 0x152637, .65,
							new TextureOptions(1, false, i % 2 == 0));
						texture.data.automaticBatching = false; sources.push(texture); textures.push(texture);
						if (arrayMode)
						{
							var family = new TextureArrayFamily("webgl-sampler-capacity-" + i);
							family.addTexture(texture); families.push(family);
						}
					}
					var programs = context.batchShaderCompilations;
					for (count in [4, 3, 4, 3])
					{
						var root = new Sprite(); roots.push(root);
						for (i in 0...count) { var image = new Image(textures[i]); image.x = i * 16; root.addChild(image); }
						painter.renderToTarget(root, context, target.renderTarget, 80, 20, new Matrix(), 1, 0x112233, 1, true);
						Assert.equals(programs, context.batchShaderCompilations);
						if (count == 3)
						{
							Assert.equals(0, Std.int(GL.getUniform(handle.program, handle.samplerLocations[3])));
							GL.useProgram(handle.program); GL.uniform1i(handle.samplerLocations[3], 3);
							context.invalidateRenderStateCache();
							painter.renderToTarget(root, context, target.renderTarget, 80, 20, new Matrix(), 1, 0x112233, 1, true);
							Assert.equals(0, Std.int(GL.getUniform(handle.program, handle.samplerLocations[3])));
						}
						var actual = context.captureRenderTarget(target.renderTarget);
						context.maxBatchTextureSlots = 1;
						painter.renderToTarget(root, context, target.renderTarget, 80, 20, new Matrix(), 1, 0x112233, 1, true);
						context.maxBatchTextureSlots = 4;
						var reference = context.captureRenderTarget(target.renderTarget);
						for (y in 0...20) for (x in 0...80) Assert.equals(reference.getPixel32(x, y), actual.getPixel32(x, y));
						actual.dispose(); reference.dispose();
						Assert.equals(GL.NO_ERROR, GL.getError());
					}
				}
			}
			catch (error:Dynamic) { cleanup(); throw error; }
			cleanup();
		}
		#end
	}
}
