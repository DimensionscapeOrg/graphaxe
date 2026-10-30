package support;

import gx._internal.lime.rendering.GLRenderContext;
import gx.display.Image;
import gx.display.Sprite;
import gx.filters.ColorMatrixFilter;
import gx.filters.FragmentFilter;
import gx.math.Matrix;
import gx.rendering.Painter;
import gx.rendering.SDFMaterial;
import gx.rendering.UiShaderVariant;
import gx.runtime.Viewport;
import gx.textures.RenderTexture;
import gx.textures.Texture;
import gx.textures.TextureArrayFamily;
import lime.graphics.opengl.GL;

/** Native/WebGL program-cache, first-draw pixel and recovery oracle. Not GPU timing. */
@:access(gx._internal.lime.rendering.GLRenderContext)
class UiShaderPreparationOracle
{
	public static function run(context:GLRenderContext):Dynamic
	{
		var checks = 0, errors:Array<String> = [], root = new Sprite(), painter = new Painter();
		var sources:Array<Texture> = [], family = new TextureArrayFamily("ui-shader-preparation");
		var target = new RenderTexture(null, 64, 20, true, false, 1), filter = new ColorMatrixFilter();
		function check(ok:Bool, label:String):Void { checks++; if (!ok && errors.length < 16) errors.push(label); }
		function draw():Void painter.renderToTarget(root, context, target.renderTarget, 64, 20, new Matrix(), 1, 0x102030, 1, true);
		function same(a:gx.display.BitmapData, b:gx.display.BitmapData, label:String):Void
		{
			var equal = true;
			for (y in 0...a.height) for (x in 0...a.width)
			{
				var av = a.getPixel32(x, y), bv = b.getPixel32(x, y);
				for (shift in [0, 8, 16, 24]) if (Math.abs(((av >>> shift) & 255) - ((bv >>> shift) & 255)) > 1) equal = false;
			}
			check(equal, label);
		}
		try
		{
			var cold = UiShaderVariant.distanceField(SINGLE);
			var programs = context.shaderProgramCompilations;
			check(!context.isUiShaderPreparationAvailable() && !context.supportsUiShader(cold) && !context.isUiShaderReady(cold), "Cold metadata queries do not initialize GL");
			check(context.shaderProgramCompilations == programs && context.program == null, "Cold queries create no programs");
			for (i in 0...8)
			{
				var texture = Texture.fromColor(12, 12, 0x779955 + i * 0x10203, .65 + (i % 4) * .06);
				texture.data.automaticBatching = false; sources.push(texture);
				if (i >= 4) family.addTexture(texture);
			}
			context.getMaxBatchTextureSlots();
			var arrays = context.supportsTextureArrays();
			for (mode in [gx.rendering.TextureBatchMode.SINGLE, gx.rendering.TextureBatchMode.MULTI_SAMPLER, gx.rendering.TextureBatchMode.TEXTURE_ARRAY])
			{
				if (mode == TEXTURE_ARRAY && !arrays) continue;
				for (msdf in [false, true]) for (effect in ["basic", "outline", "glow", "shadow"])
				{
					root.removeChildren(0, -1, true);
					var count = mode == SINGLE ? 1 : 3;
					for (i in 0...count)
					{
						var source = sources[i + (mode == TEXTURE_ARRAY ? 4 : 0)];
						var material = new SDFMaterial(.2, .4); material.mode = effect; material.multiChannel = msdf;
						material.texture = source; material.outerThreshold = .15; material.outerAlphaStart = .75; material.shadowOffsetX = 1;
						var image = new Image(source); image.material = material; image.x = i * 16; root.addChild(image);
					}
					draw(); var reference = context.captureRenderTarget(target.renderTarget);
					check(GL.getError()==GL.NO_ERROR,"Lazy SDF GL state: "+mode+"/"+effect+"/"+msdf);
					context.invalidate();
					check(GL.getError()==GL.NO_ERROR,"SDF invalidation GL state: "+mode+"/"+effect+"/"+msdf);
					context.getMaxBatchTextureSlots();
					check(GL.getError()==GL.NO_ERROR,"SDF reinitialization GL state: "+mode+"/"+effect+"/"+msdf);
					var variant = UiShaderVariant.distanceField(mode, mode == MULTI_SAMPLER ? count : 1, effect, msdf, effect == "shadow");
					programs = context.shaderProgramCompilations;
					var uploads = context.getTextureUploadCount(), draws = context.getDrawCallCount();
					check(context.supportsUiShader(variant) && !context.isUiShaderReady(variant), "Generation invalidation clears UI readiness");
					check(context.shaderProgramCompilations == programs, "Initialized queries do not compile");
					check(context.prepareUiShader(variant) && context.isUiShaderReady(variant), "Exact SDF preparation succeeds");
					check(context.shaderProgramCompilations == programs + 1, "SDF preparation links one program");
					check(context.getTextureUploadCount() == uploads && context.getDrawCallCount() == draws && context.simpleQuadVertexBuffer == null, "Preparation uploads/draws/allocates no geometry");
					programs = context.shaderProgramCompilations;
					check(context.prepareUiShader(variant) && context.shaderProgramCompilations == programs, "Preparation is idempotent");
					draw(); var actual = context.captureRenderTarget(target.renderTarget);
					check(context.shaderProgramCompilations == programs, "Prepared SDF first draw links no programs: " + mode + "/" + effect + "/" + msdf);
					same(actual, reference, "Prepared SDF pixels match lazy draw"); actual.dispose(); reference.dispose();
					check(GL.getError()==GL.NO_ERROR,"Prepared SDF GL state: "+mode+"/"+effect+"/"+msdf);
					if (mode == MULTI_SAMPLER)
					{
						check(context.isUiShaderReady(UiShaderVariant.distanceField(mode, 4, effect, msdf, effect == "shadow")), "Compatible SDF widths share readiness");
						var saved = context.maxBatchTextureSlots; context.maxBatchTextureSlots = 2;
						check(!context.supportsUiShader(variant) && !context.isUiShaderReady(variant), "Cached capacity cannot override active profile limits"); context.maxBatchTextureSlots = saved;
					}
				}
			}
			for (passFilter in ([filter, new NonUnitPreparationFilter()]:Array<FragmentFilter>))
			{
				var pass = passFilter.getShaderVariants()[0];
				context.invalidate(); context.getMaxBatchTextureSlots();
				check(GL.getError()==GL.NO_ERROR,"Filter preparation reinitialization GL state");
				check(context.prepareUiShader(pass) && context.isUiShaderReady(pass), "Filter preparation uses the drawing cache");
				programs = context.shaderProgramCompilations;
				passFilter.runPass(context, target, sources[0], 64, 20, passFilter);
				check(context.shaderProgramCompilations == programs && context.simpleQuadProgram == null, "Prepared filter first draw does not link filter or ordinary quad shaders");
				var prepared = context.captureRenderTarget(target.renderTarget);
				check(GL.getError()==GL.NO_ERROR,"Prepared filter GL state");
				context.invalidate(); passFilter.runPass(context, target, sources[0], 64, 20, passFilter);
				check(GL.getError()==GL.NO_ERROR,"Lazy filter reinitialization GL state");
				var lazy = context.captureRenderTarget(target.renderTarget); same(prepared, lazy, "Prepared filter pixels match lazy filter"); prepared.dispose(); lazy.dispose();
				context.beginFrame(new Viewport(0, 0, 64, 20, 1), new Matrix(), 0, 1, true, target.renderTarget);
				var rejected = false;
				try context.prepareUiShader(pass) catch (_:gx.errors.StateError) rejected = true;
				context.endFrame(); check(rejected, "Preparation is rejected even for ready shaders inside rendering");
				if (passFilter != filter) passFilter.dispose();
			}
			var savedSlots = context.maxBatchTextureSlots; context.maxBatchTextureSlots = 1;
			check(context.supportsUiShader(UiShaderVariant.filterPass(filter, 2)), "A narrower batch policy does not disable directly bound filter inputs");
			context.maxBatchTextureSlots = savedSlots;
			var invalid = UiShaderVariant.filterProgram("preparation-failed", filter.getVertexShaderSource(), "not a shader");
			programs = context.shaderProgramCompilations; var rejected = false;
			try context.prepareUiShader(invalid) catch (_:Dynamic) rejected = true;
			check(rejected && !context.isUiShaderReady(invalid) && context.shaderProgramCompilations == programs, "Failed compile is not cached or counted as success");
			var retry = UiShaderVariant.filterProgram(invalid.filterKey, filter.getVertexShaderSource(), filter.getFragmentShaderSource());
			check(context.prepareUiShader(retry) && context.isUiShaderReady(retry), "An explicit corrected retry can succeed");
			check(GL.getError() == GL.NO_ERROR, "Preparation leaves no GL error");
		}
		catch (error:Dynamic) errors.push(Std.string(error));
		root.dispose(); filter.dispose(); target.dispose(); family.dispose(); for (source in sources) source.dispose();
		return {success:errors.length == 0, assertions:checks, errors:errors};
	}
}

private class NonUnitPreparationFilter extends FragmentFilter
{
	public override function usesDefaultVertexShaderSource():Bool return false;
}
