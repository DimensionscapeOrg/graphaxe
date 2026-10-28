package cases.rendering;

import gx._internal.lime.rendering.GLRenderContext;
import gx.display.Quad;
import gx.math.Matrix;
import gx.math.Rectangle;
import gx.runtime.Viewport;
import gx.textures.RenderTexture;
import gx.textures.Texture;
import gx.textures.TextureOptions;
import lime.graphics.opengl.GL;
import utest.Assert;
import utest.Test;

@:access(lime.graphics.opengl.GL)
@:access(gx._internal.lime.rendering.GLRenderContext)
class TextureCopyLifetimeWebGlTest extends Test
{
	public function testNativeAttachmentAndDisposalState():Void
	{
		#if (js && html5)
		for (api in ["webgl", "webgl2"]) {
			var canvas = js.Browser.document.createCanvasElement(); canvas.width = 32; canvas.height = 32;
			var native:Dynamic = canvas.getContext(api);
			if (native == null) { Assert.pass(); continue; }
			var previous = GL.context; GL.context = cast native; var context = new GLRenderContext();
			var result = support.TextureCopyLifetimeOracle.run(context); context.dispose(); GL.context = previous;
			Assert.isTrue(result.success, haxe.Json.stringify(result));
		}
		#end
	}

	public function testFailedWritesReleaseAttachmentsAndRestoreParent():Void
	{
		#if (js && html5)
		for (api in ["webgl", "webgl2"])
		{
			var canvas = js.Browser.document.createCanvasElement(); canvas.width = 32; canvas.height = 32;
			var native:Dynamic = canvas.getContext(api);
			if (native == null) { Assert.pass(); continue; }
			var previous = GL.context; GL.context = cast native;
			var failures:Array<String> = [];
			for (method in ["framebufferTexture2D", "checkFramebufferStatus", "incomplete", "drawElements", "generateMipmap", "detach"])
			{
				var context = new GLRenderContext(), parent = new RenderTexture(null, 16, 16, true, true, 1);
				var source = Texture.fromColor(4, 4, 0x2277DD), destination = Texture.fromColor(4, 4, 0x112233, 1, new TextureOptions(1, true));
				var quad = new Quad(16, 16, 0x55AA33);
				context.prepareTexture(source); context.prepareTexture(destination);
				context.beginFrame(new Viewport(0, 0, 16, 16), new Matrix(), 0x112233, 1, true, parent.renderTarget);
				context.pushClipRect(new Rectangle(2, 2, 10, 10));
				var framebuffer = GL.getParameter(GL.FRAMEBUFFER_BINDING), read = api == "webgl2" ? GL.createFramebuffer() : null;
				if (read != null) GL.bindFramebuffer(GL.READ_FRAMEBUFFER, read);
				var failMethod = method == "incomplete" ? "checkFramebufferStatus" : method == "detach" ? "framebufferTexture2D" : method;
				var original:Dynamic = Reflect.field(native, failMethod), injected:Dynamic = {message:"Injected texture write failure"}, triggered = false;
				Reflect.setField(native, failMethod, Reflect.makeVarArgs(function(args:Array<Dynamic>):Dynamic {
					if (!triggered && (method != "detach" || args[3] == null)) {
						triggered = true;
						if (method == "incomplete") return GL.FRAMEBUFFER_INCOMPLETE_ATTACHMENT;
						// Attachment can have taken effect before a wrapper reports failure.
						if (method == "framebufferTexture2D") Reflect.callMethod(native, original, args);
						throw injected;
					}
					return Reflect.callMethod(native, original, args);
				}));
				var revision = destination.data.contentRevision, caught:Dynamic = null;
				try context.drawTextureToTexture(destination, source) catch (error:Dynamic) caught = error;
				Reflect.setField(native, failMethod, original);
				function check(ok:Bool, detail:String):Void { if (!ok && failures.length < 30) failures.push(api + ":" + method + " " + detail); }
				check(triggered && caught != null, "expected injected failure");
				if (method != "incomplete") check(caught == injected, "original exception preserved");
				check(destination.data.contentRevision == revision + (method == "detach" ? 1 : 0), "only a completed write publishes its revision");
				check(GL.getParameter(GL.FRAMEBUFFER_BINDING) == framebuffer && context.currentFramebuffer == framebuffer, "parent draw binding/cache restored");
				if (read != null) check(GL.getParameter(GL.READ_FRAMEBUFFER_BINDING) == read, "independent read binding restored");
				check(context.frameStateStack.length == 1 && context.clipStateStack.length == 1 && context.isFrameActive(), "parent scope restored");
				check(GL.isEnabled(GL.SCISSOR_TEST) && context.currentScissorWidth == 10, "parent scissor restored");
				if (method == "detach") check(context.textureWriteFramebuffer == null, "failed detach retires scratch framebuffer");
				else {
					GL.bindFramebuffer(GL.FRAMEBUFFER, context.textureWriteFramebuffer);
					check(GL.getFramebufferAttachmentParameter(GL.FRAMEBUFFER, GL.COLOR_ATTACHMENT0, GL.FRAMEBUFFER_ATTACHMENT_OBJECT_TYPE) == GL.NONE, "failed copy retains no destination attachment");
					context.restoreFramebufferBindings(framebuffer, read);
				}
				context.drawTextureToTexture(destination, source);
				var pixels = context.captureTextureData(destination.data);
				check(pixels.getPixel32(1, 1) == 0xFF2277DD, "retry produces correct pixels"); pixels.dispose();
				context.drawFastQuadMesh(quad, new Matrix(), 1); context.endFrame();
				pixels = context.captureRenderTarget(parent.renderTarget);
				check(pixels.getPixel32(4, 4) == 0xFF55AA33 && pixels.getPixel32(0, 0) == 0xFF112233, "parent continues with original clip"); pixels.dispose();
				check(GL.getError() == GL.NO_ERROR, "no GL errors after failure/retry");
				context.dispose(); parent.dispose(); source.dispose(); destination.dispose(); quad.dispose(); if (read != null) GL.deleteFramebuffer(read);
			}
			GL.context = previous;
			trace("Texture write failure injection: " + api + " / 6 cases");
			Assert.equals(0, failures.length, failures.join("\n"));
		}
		#end
	}
}
