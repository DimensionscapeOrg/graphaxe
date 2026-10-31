package support;

import gx._internal.lime.rendering.GLRenderContext;
import gx._internal.lime.rendering.GLBindings;
import gx.display.Quad;
import gx.math.Matrix;
import gx.math.Rectangle;
import gx.runtime.Viewport;
import gx.textures.RenderTexture;
import gx.textures.Texture;
import haxe.io.Bytes;
import lime.graphics.opengl.GL;

/** Native/WebGL readback orientation, binding preservation and real incomplete attachment recovery. */
@:access(gx._internal.lime.rendering.GLRenderContext)
class CaptureStateOracle
{
	public static function run(context:GLRenderContext):Dynamic
	{
		var checks = 0, errors:Array<String> = [];
		function check(ok:Bool, label:String):Void { checks++; if (!ok && errors.length < 20) errors.push(label); }
		context.getMaxBatchTextureSlots();
		var parent = new RenderTexture(null, 16, 16, true, true, 1);
		var quad = new Quad(16, 8, 0xCC4422), fill = new Quad(16, 16, 0x55AA33);
		var readFramebuffer = context.hasSeparateReadFramebuffer() ? GL.createFramebuffer() : null;
		var sources:Array<Texture> = [], targets:Array<RenderTexture> = [];
		function bindRead():Void { if (readFramebuffer != null) GL.bindFramebuffer(GL.READ_FRAMEBUFFER, readFramebuffer); }
		function checkBindings(framebuffer:Dynamic, label:String):Void {
			check(GL.getParameter(GL.FRAMEBUFFER_BINDING) == framebuffer && context.currentFramebuffer == framebuffer, label + ": draw binding/cache");
			if (readFramebuffer != null) check(GLBindings.framebuffer(GL.READ_FRAMEBUFFER_BINDING) == readFramebuffer, label + ": independent read binding");
			check(context.isFrameActive() && context.frameStateStack.length == 1 && context.clipStateStack.length == 1, label + ": parent scope");
			check(GL.isEnabled(GL.SCISSOR_TEST) && context.currentScissorEnabled, label + ": parent scissor");
		}
		function beginParent():Dynamic {
			context.beginFrame(new Viewport(0, 0, 16, 16), new Matrix(), 0x112233, 1, true, parent.renderTarget);
			context.pushClipRect(new Rectangle(2, 2, 10, 10)); bindRead();
			return GL.getParameter(GL.FRAMEBUFFER_BINDING);
		}
		function finishParent(label:String):Void {
			context.drawFastQuadMesh(fill, new Matrix(), 1); context.endFrame();
			var pixels = context.captureRenderTarget(parent.renderTarget);
			check(pixels.getPixel32(4, 4) == 0xFF55AA33 && pixels.getPixel32(0, 0) == 0xFF112233, label + ": subsequent drawing retains clip");
			pixels.dispose(); check(GL.getError() == GL.NO_ERROR, label + ": no GL errors");
		}
		try
		{
			for (pma in [false, true])
			{
				var bytes = Bytes.alloc(16);
				for (i in 0...4) { bytes.set(i * 4, i < 2 ? 0xCC : 0x22); bytes.set(i * 4 + 1, 0x44); bytes.set(i * 4 + 2, i < 2 ? 0x22 : 0xCC); bytes.set(i * 4 + 3, 255); }
				var source = Texture.fromPixels(2, 2, bytes, pma); sources.push(source);
				var handle = context.uploadTexture(source.data), framebuffer = beginParent();
				var pixels = context.captureTextureData(source.data);
				check(pixels.getPixel32(0, 0) == 0xFFCC4422 && pixels.getPixel32(0, 1) == 0xFF2244CC, "sampled texture top/bottom orientation");
				check(pixels.image.premultiplied == pma, "sampled texture PMA metadata preserved"); pixels.dispose();
				checkBindings(framebuffer, "sampled texture");
				// Make only this fixture's uploaded texture zero-width: legal storage, but
				// an incomplete capture attachment. No huge allocations or driver OOM.
				context.bindTexture0(cast handle.native);
				#if (js && html5)
				GL.texImage2DWEBGL(GL.TEXTURE_2D, 0, GL.RGBA, 0, 2, 0, GL.RGBA, GL.UNSIGNED_BYTE, null);
				#else
				GL.texImage2D(GL.TEXTURE_2D, 0, GL.RGBA, 0, 2, 0, GL.RGBA, GL.UNSIGNED_BYTE, cast null);
				#end
				var threw = false;
				try { var unexpected = context.captureTextureData(source.data); unexpected.dispose(); } catch (_:gx.errors.RenderError) threw = true;
				check(threw, "real incomplete texture capture rejected"); checkBindings(framebuffer, "incomplete texture");
				context.releaseTextureData(source.data);
				pixels = context.captureTextureData(source.data);
				check(pixels.getPixel32(0, 1) == 0xFF2244CC, "capture retry after source reload"); pixels.dispose();
				checkBindings(framebuffer, "reloaded texture"); finishParent("sampled texture");
			}
			for (samples in [1, 2])
			{
				if (samples > 1 && context.resolveRequestedRenderTargetSamples(samples) < 2) continue;
				var target = new RenderTexture(null, 16, 16, true, true, 1, samples); targets.push(target);
				context.beginFrame(new Viewport(0, 0, 16, 16), new Matrix(), 0x2244CC, 1, true, target.renderTarget);
				context.drawFastQuadMesh(quad, new Matrix(), 1); bindRead();
				var activeFramebuffer = GL.getParameter(GL.FRAMEBUFFER_BINDING);
				var activePixels = context.captureRenderTarget(target.renderTarget);
				check(activePixels.getPixel32(4, 4) == 0xFFCC4422 && activePixels.getPixel32(4, 12) == 0xFF2244CC, "capture currently bound target reads its attachment"); activePixels.dispose();
				check(GL.getParameter(GL.FRAMEBUFFER_BINDING) == activeFramebuffer && context.currentFramebuffer == activeFramebuffer, "active target draw binding/cache");
				if (readFramebuffer != null) check(GLBindings.framebuffer(GL.READ_FRAMEBUFFER_BINDING) == readFramebuffer, "active target independent read binding");
				check(GL.getError() == GL.NO_ERROR, "active target capture has no GL errors"); context.endFrame();
				var framebuffer = beginParent();
				if (samples > 1) {
					var handle = context.renderTargetHandles.get(target.renderTarget); handle.resolveDirty = true;
					context.resolveRenderTargetHandleIfNeeded(handle);
					check(!handle.resolveDirty, "successful direct resolve clears dirty flag"); checkBindings(framebuffer, "direct MSAA resolve");
					handle.resolveDirty = true;
				}
				var pixels = context.captureTextureData(target.data);
				check(pixels.getPixel32(4, 4) == 0xFFCC4422 && pixels.getPixel32(4, 12) == 0xFF2244CC, "single/MSAA target top/bottom orientation");
				check(pixels.image.premultiplied == target.data.premultipliedAlpha, "target PMA metadata preserved"); pixels.dispose();
				checkBindings(framebuffer, "render target"); finishParent("render target");
			}
		}
		catch (error:Dynamic) errors.push(Std.string(error));
		context.endFrame();
		for (source in sources) source.dispose(); for (target in targets) target.dispose();
		if (readFramebuffer != null) GL.deleteFramebuffer(readFramebuffer);
		parent.dispose(); quad.dispose(); fill.dispose();
		return {success:errors.length == 0, assertions:checks, errors:errors};
	}
}
