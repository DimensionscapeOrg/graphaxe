package support;

import gx._internal.lime.rendering.GLRenderContext;
import gx._internal.lime.rendering.GLBindings;
import gx.display.Quad;
import gx.math.Matrix;
import gx.math.Rectangle;
import gx.runtime.Viewport;
import gx.textures.RenderTexture;
import gx.textures.Texture;
import gx.textures.TextureOptions;
import haxe.io.Bytes;
import lime.graphics.opengl.GL;

/** Real native/WebGL attachment and binding checks; no memory exhaustion or simulated disposal. */
@:access(gx._internal.lime.rendering.GLRenderContext)
class TextureCopyLifetimeOracle
{
	public static function run(context:GLRenderContext):Dynamic
	{
		var checks = 0, errors:Array<String> = [];
		function check(ok:Bool, label:String):Void { checks++; if (!ok && errors.length < 24) errors.push(label); }
		context.getMaxBatchTextureSlots();
		var parent = new RenderTexture(null, 16, 16, true, true, 1), fill = new Quad(16, 16, 0x55AA33);
		var readFramebuffer = context.hasSeparateReadFramebuffer() ? GL.createFramebuffer() : null;
		var sources:Array<Texture> = [], destinations:Array<Texture> = [];
		var released = new RenderTexture(null, 4, 4, true, false, 1);
		function checkDetached(label:String):Void {
			var draw:Dynamic = GL.getParameter(GL.FRAMEBUFFER_BINDING);
			var read:Dynamic = context.hasSeparateReadFramebuffer() ? GLBindings.framebuffer(GL.READ_FRAMEBUFFER_BINDING) : null;
			GL.bindFramebuffer(GL.FRAMEBUFFER, context.textureWriteFramebuffer);
			check(GL.getFramebufferAttachmentParameter(GL.FRAMEBUFFER, GL.COLOR_ATTACHMENT0, GL.FRAMEBUFFER_ATTACHMENT_OBJECT_TYPE) == GL.NONE,
				label + ": scratch framebuffer has no texture attachment");
			context.restoreFramebufferBindings(draw, read);
		}
		try
		{
			for (pma in [false, true]) for (mipmaps in [false, true])
			{
				var bytes = Bytes.alloc(16);
				for (i in 0...4) { bytes.set(i * 4, i < 2 ? 0xCC : 0x22); bytes.set(i * 4 + 1, 0x44); bytes.set(i * 4 + 2, i < 2 ? 0x22 : 0xCC); bytes.set(i * 4 + 3, 255); }
				var source = Texture.fromPixels(2, 2, bytes, pma); sources.push(source);
				var destination = Texture.fromColor(4, 4, 0x112233, 1, new TextureOptions(1, mipmaps, pma)); destinations.push(destination);
				context.beginFrame(new Viewport(0, 0, 16, 16), new Matrix(), 0x112233, 1, true, parent.renderTarget);
				context.pushClipRect(new Rectangle(2, 2, 10, 10));
				var framebuffer = GL.getParameter(GL.FRAMEBUFFER_BINDING);
				if (readFramebuffer != null) GL.bindFramebuffer(GL.READ_FRAMEBUFFER, readFramebuffer);
				var revision = destination.data.contentRevision;
				context.drawTextureToTexture(destination, source, 1, 1);
				check(GL.getParameter(GL.FRAMEBUFFER_BINDING) == framebuffer && context.currentFramebuffer == framebuffer, "copy restores draw binding/cache");
				if (readFramebuffer != null) check(GLBindings.framebuffer(GL.READ_FRAMEBUFFER_BINDING) == readFramebuffer, "copy preserves independent read binding");
				check(context.frameStateStack.length == 1 && context.clipStateStack.length == 1 && context.isFrameActive(), "copy restores parent scope");
				check(GL.isEnabled(GL.SCISSOR_TEST) && context.currentScissorWidth == 10, "copy restores parent scissor");
				check(destination.data.contentRevision == revision + 1 && destination.data.pixels == null, "successful copy publishes one GPU revision");
				checkDetached("successful copy");
				var pixels = context.captureTextureData(destination.data);
				check(pixels.getPixel32(1, 1) == 0xFFCC4422 && pixels.getPixel32(1, 2) == 0xFF2244CC && pixels.getPixel32(0, 0) == 0xFF112233, "copy preserves offsets, top/bottom orientation and untouched texels");
				check(pixels.image.premultiplied == pma, "copy retains PMA metadata"); pixels.dispose();
				destination.dispose(); checkDetached("disposed destination");
				context.drawFastQuadMesh(fill, new Matrix(), 1); context.endFrame();
				pixels = context.captureRenderTarget(parent.renderTarget);
				check(pixels.getPixel32(4, 4) == 0xFF55AA33 && pixels.getPixel32(0, 0) == 0xFF112233, "parent drawing retains clip after destination disposal"); pixels.dispose();
				check(GL.getError() == GL.NO_ERROR, "copy/disposal leaves no GL errors");
			}
			// A render-target texture can participate in a multi-texture batch, not just unit zero.
			var handle = context.prepareTexture(released);
			context.bindTextureAt(0, cast handle.native, true, handle.glTarget);
			context.bindTextureAt(2, cast handle.native, true, handle.glTarget);
			var memory = context.getTextureMemoryStats().totalBytes;
			released.dispose();
			for (unit in [0, 2]) {
				check(context.currentBoundTextures[unit] == null, "disposed target clears cached texture unit " + unit);
				context.activateTextureUnit(unit);
				check(GL.getParameter(GL.TEXTURE_BINDING_2D) == null, "disposed target clears native texture unit " + unit);
			}
			check(context.currentTexture0 == null, "disposed target clears unit-zero alias");
			check(context.getTextureMemoryStats().totalBytes < memory, "disposed target removed from resident accounting");
			check(GL.getError() == GL.NO_ERROR, "target disposal leaves no GL errors");
			// Scratch FBO is reusable, including outside an active frame.
			var destination = Texture.fromColor(4, 4, 0x112233); destinations.push(destination);
			var scratch = context.textureWriteFramebuffer;
			if (readFramebuffer != null) GL.bindFramebuffer(GL.READ_FRAMEBUFFER, readFramebuffer);
			context.drawTextureToTexture(destination, sources[0], 1, 1);
			check(!context.isFrameActive() && context.frameStateStack.length == 0, "standalone copy leaves no active scope");
			if (readFramebuffer != null) check(GLBindings.framebuffer(GL.READ_FRAMEBUFFER_BINDING) == readFramebuffer, "standalone copy preserves independent read binding");
			check(context.textureWriteFramebuffer == scratch, "copy reuses scratch framebuffer"); checkDetached("standalone copy");
			check(GL.getError() == GL.NO_ERROR, "standalone copy leaves no GL errors");
		}
		catch (error:Dynamic) errors.push(Std.string(error));
		context.endFrame();
		for (source in sources) source.dispose(); for (destination in destinations) destination.dispose();
		released.dispose(); parent.dispose(); fill.dispose();
		if (readFramebuffer != null) GL.deleteFramebuffer(readFramebuffer);
		return {success:errors.length == 0, assertions:checks, errors:errors};
	}
}
