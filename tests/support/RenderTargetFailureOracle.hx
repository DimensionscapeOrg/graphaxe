package support;

import gx._internal.lime.rendering.GLRenderContext;
import gx._internal.lime.rendering.GLBindings;
import gx.display.Quad;
import gx.math.Matrix;
import gx.math.Rectangle;
import gx.rendering.RenderTarget;
import gx.runtime.Viewport;
import gx.textures.RenderTexture;
import lime.graphics.opengl.GL;

/** Real incomplete attachments, never deliberate GPU exhaustion. Native and WebGL. */
@:access(gx._internal.lime.rendering.GLRenderContext)
@:access(gx.rendering.RenderTarget)
class RenderTargetFailureOracle
{
	public static function run(context:GLRenderContext):Dynamic
	{
		var checks = 0, errors:Array<String> = [], cases:Array<String> = [];
		function check(ok:Bool, label:String):Void { checks++; if (!ok && errors.length < 20) errors.push(label); }
		var parent = new RenderTexture(null, 16, 16, true, true, 1), quad = new Quad(16, 16, 0x55AA33);
		context.getMaxBatchTextureSlots();
		var targets:Array<RenderTarget> = [], sentinel = GL.createRenderbuffer();
		var readFramebuffer = context.msaaRenderTargetsSupported ? GL.createFramebuffer() : null;
		try
		{
			for (samples in [1, 2]) for (scope in ["frame", "standalone", "nested"])
			{
				if (samples > 1 && context.resolveRequestedRenderTargetSamples(samples) < 2) continue;
				var label = scope + "/" + samples; cases.push(label);
				if (scope == "nested") {
					context.beginFrame(new Viewport(0, 0, 16, 16), new Matrix(), 0x112233, 1, true, parent.renderTarget);
					context.pushClipRect(new Rectangle(2, 2, 10, 10));
				}
				// A zero-width attachment is a legal texture allocation but an incomplete
				// framebuffer. This exercises real driver rejection without huge allocations.
				var failed = new RenderTarget(0, 16, null, true, samples); targets.push(failed);
				var framebuffer = GL.getParameter(GL.FRAMEBUFFER_BINDING); GL.bindRenderbuffer(GL.RENDERBUFFER, sentinel);
				if (readFramebuffer != null) GL.bindFramebuffer(GL.READ_FRAMEBUFFER, readFramebuffer);
				var depth = context.frameStateStack.length, clips = context.clipStateStack.length;
				var memory = context.getTextureMemoryStats().totalBytes, threw = false;
				try switch (scope) {
					case "frame": context.beginFrame(new Viewport(0, 0, 16, 16), new Matrix(), 0, 1, true, failed);
					case "standalone": context.beginOffscreenPass(new Viewport(0, 0, 16, 16), 0, 1, true, failed);
					default: context.pushRenderTarget(failed, new Viewport(0, 0, 16, 16));
				} catch (_:gx.errors.RenderError) threw = true;
				check(threw, label + ": real incomplete target is rejected");
				check(context.isFrameActive() == (scope == "nested"), label + ": original scope activity is retained");
				check(context.frameStateStack.length == depth && context.clipStateStack.length == clips, label + ": target and clip stacks are unchanged");
				check(GL.getParameter(GL.FRAMEBUFFER_BINDING) == framebuffer && context.currentFramebuffer == framebuffer, label + ": framebuffer state restored");
				check(GL.getParameter(GL.RENDERBUFFER_BINDING) == sentinel, label + ": renderbuffer binding restored");
				if (readFramebuffer != null) check(GLBindings.framebuffer(GL.READ_FRAMEBUFFER_BINDING) == readFramebuffer, label + ": separate read framebuffer restored");
				check(failed.__nativeHandle == null && !context.renderTargetHandles.exists(failed), label + ": failed target remains unpublished");
				check(context.getTextureMemoryStats().totalBytes == memory, label + ": failed allocation is not accounted as resident");
				if (scope == "nested") {
					context.drawFastQuadMesh(quad, new Matrix(), 1);
					context.endFrame();
					var pixels = context.captureRenderTarget(parent.renderTarget);
					check(pixels.getPixel32(4, 4) == 0xFF55AA33 && pixels.getPixel32(0, 0) == 0xFF112233, label + ": parent rendering and clip survive"); pixels.dispose();
				}
				// Correct only the fixture metadata, proving no failed handle was cached.
				failed.width = 16;
				var previousRead:Dynamic = readFramebuffer != null ? GLBindings.framebuffer(GL.READ_FRAMEBUFFER_BINDING) : null;
				context.ensureRenderTarget(failed);
				if (readFramebuffer != null) check(GLBindings.framebuffer(GL.READ_FRAMEBUFFER_BINDING) == previousRead, label + ": successful allocation preserves read framebuffer");
				context.beginFrame(new Viewport(0, 0, 16, 16), new Matrix(), 0x336699, 1, true, failed);
				context.endFrame();
				var pixels = context.captureRenderTarget(failed);
				check(pixels.getPixel32(4, 4) == 0xFF336699, label + ": retry creates usable single/MSAA storage"); pixels.dispose();
				check(GL.getError() == GL.NO_ERROR, label + ": rejection and retry leave no GL error");
			}
		}
		catch (error:Dynamic) errors.push(Std.string(error));
		context.endFrame(); for (target in targets) context.releaseRenderTargetHandle(target);
		GL.bindRenderbuffer(GL.RENDERBUFFER, null); GL.deleteRenderbuffer(sentinel);
		if (readFramebuffer != null) GL.deleteFramebuffer(readFramebuffer);
		parent.dispose(); quad.dispose();
		return {success:errors.length == 0, assertions:checks, errors:errors, cases:cases};
	}
}
