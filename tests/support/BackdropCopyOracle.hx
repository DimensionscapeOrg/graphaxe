package support;

import gx._internal.lime.rendering.GLRenderContext;
import gx._internal.lime.rendering.GLBindings;
import gx.display.Quad;
import gx.math.Matrix;
import gx.math.Rectangle;
import gx.runtime.Viewport;
import gx.textures.RenderTexture;
import lime.graphics.opengl.GL;

/** Backdrop copy pixels and parent state on native GL and both WebGL versions. */
@:access(gx._internal.lime.rendering.GLRenderContext)
class BackdropCopyOracle
{
	public static function run(context:GLRenderContext):Dynamic
	{
		var checks = 0, errors:Array<String> = [], targets:Array<RenderTexture> = [];
		function check(ok:Bool, label:String):Void { checks++; if (!ok && errors.length < 24) errors.push(label); }
		context.getMaxBatchTextureSlots();
		var quad = new Quad(16, 8, 0xCC4422), fill = new Quad(16, 16, 0x55AA33);
		var read = context.hasSeparateReadFramebuffer() ? GL.createFramebuffer() : null;
		try
		{
			for (sourceSamples in [1, 2]) for (destinationSamples in [1, 2]) for (region in ["inside", "partial", "outside", "viewport"])
			{
				if ((sourceSamples > 1 || destinationSamples > 1) && context.resolveRequestedRenderTargetSamples(2) < 2) continue;
				var parent = new RenderTexture(null, 16, 16, true, true, 1, sourceSamples); targets.push(parent);
				var destination = new RenderTexture(null, 8, 8, true, true, 1, destinationSamples); targets.push(destination);
				context.beginFrame(new Viewport(0, 0, 16, 16), new Matrix(), 0x2244CC, 1, true, parent.renderTarget);
				context.drawFastQuadMesh(quad, new Matrix(), 1);
				var nested = region == "viewport";
				if (nested) context.beginExternalDraw(new Viewport(4, 4, 8, 8));
				context.pushClipRect(new Rectangle(2, 2, 10, 10));
				var draw = GL.getParameter(GL.FRAMEBUFFER_BINDING);
				var clipWidth = context.currentScissorWidth;
				var viewX = context.currentViewportX, viewY = context.currentViewportY, viewWidth = context.currentViewportWidth, viewHeight = context.currentViewportHeight;
				if (read != null) GL.bindFramebuffer(GL.READ_FRAMEBUFFER, read);
				var rect = switch (region) { case "partial": new Rectangle(-2, -2, 8, 8); case "outside": new Rectangle(20, 20, 8, 8); case "viewport": new Rectangle(0, 0, 8, 8); default: new Rectangle(2, 2, 8, 8); };
				var out = new Rectangle(), result = context.copyCurrentRenderTargetToTexture(destination, rect, out);
				check(result == out && out.x == viewX + rect.x && out.y == viewY + viewHeight - rect.y - 8 && out.width == 8 && out.height == 8, "copy preserves backdrop rectangle contract");
				check(GL.getParameter(GL.FRAMEBUFFER_BINDING) == draw && context.currentFramebuffer == draw, "copy preserves draw binding/cache");
				if (read != null) check(GLBindings.framebuffer(GL.READ_FRAMEBUFFER_BINDING) == read, "copy preserves independent read binding, including empty intersections");
				check(context.frameStateStack.length == (nested ? 2 : 1) && context.clipStateStack.length == 1 && context.isFrameActive(), "copy retains parent scope");
				check(GL.isEnabled(GL.SCISSOR_TEST) && context.currentScissorWidth == clipWidth, "copy retains parent clip");
				check(context.currentViewportX == viewX && context.currentViewportY == viewY && context.currentViewportWidth == viewWidth && context.currentViewportHeight == viewHeight, "copy retains parent viewport");
				var pixels = context.captureRenderTarget(destination.renderTarget);
				for (y in 0...8) for (x in 0...8) {
					var sx = Std.int(rect.x) + x + (nested ? 4 : 0), sy = Std.int(rect.y) + y + (nested ? 4 : 0);
					var expected = sx < 0 || sy < 0 || sx >= 16 || sy >= 16 ? 0 : sy < 8 ? 0xFFCC4422 : 0xFF2244CC;
					check(pixels.getPixel32(x, y) == expected, "copy preserves clipped texels and top-left orientation: " + region);
				}
				pixels.dispose(); context.drawFastQuadMesh(fill, new Matrix(), 1);
				if (nested) context.endExternalDraw(); context.endFrame();
				pixels = context.captureRenderTarget(parent.renderTarget);
				check(pixels.getPixel32(nested ? 8 : 4, nested ? 8 : 4) == 0xFF55AA33 && pixels.getPixel32(0, 0) == 0xFFCC4422 && pixels.getPixel32(15, 15) == 0xFF2244CC, "parent resumes with original clip"); pixels.dispose();
				check(GL.getError() == GL.NO_ERROR, "copy and continued drawing have no GL errors");
			}
			var parent = new RenderTexture(null, 16, 16, true, true, 1); targets.push(parent);
			context.beginFrame(new Viewport(0, 0, 16, 16), new Matrix(), 0x2244CC, 1, true, parent.renderTarget);
			var threw = false;
			try context.copyCurrentRenderTargetToTexture(parent, new Rectangle(0, 0, 16, 16)) catch (_:gx.errors.RenderError) threw = true;
			check(threw, "self-copy is rejected before clearing the source");
			check(context.frameStateStack.length == 1 && context.currentRenderTargetHandle == context.renderTargetHandles.get(parent.renderTarget), "self-copy rejection retains source scope");
			var pixels = context.captureRenderTarget(parent.renderTarget);
			check(pixels.getPixel32(4, 4) == 0xFF2244CC, "self-copy rejection leaves source pixels intact"); pixels.dispose(); context.endFrame();
			check(GL.getError() == GL.NO_ERROR, "self-copy rejection leaves no GL errors");
		}
		catch (error:Dynamic) errors.push(Std.string(error) + haxe.CallStack.toString(haxe.CallStack.exceptionStack()));
		context.endFrame(); for (target in targets) target.dispose(); quad.dispose(); fill.dispose(); if (read != null) GL.deleteFramebuffer(read);
		return {success:errors.length == 0, assertions:checks, errors:errors};
	}
}
