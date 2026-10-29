package cases.rendering;

import gx._internal.lime.rendering.GLRenderContext;
import gx.display.Quad;
import gx.math.Matrix;
import gx.math.Rectangle;
import gx.runtime.Viewport;
import gx.textures.RenderTexture;
import lime.graphics.opengl.GL;
import utest.Assert;
import utest.Test;

@:access(lime.graphics.opengl.GL)
@:access(gx._internal.lime.rendering.GLRenderContext)
class BackdropCopyWebGlTest extends Test
{
	public function testCopyPixelsAndBindings():Void
	{
		#if (js && html5)
		for (api in ["webgl", "webgl2"]) {
			var canvas = js.Browser.document.createCanvasElement(); canvas.width = 32; canvas.height = 32;
			var native:Dynamic = canvas.getContext(api);
			if (native == null) { Assert.pass(); continue; }
			var previous = GL.context; GL.context = cast native; var context = new GLRenderContext();
			var result = support.BackdropCopyOracle.run(context); context.dispose(); GL.context = previous;
			Assert.isTrue(result.success, haxe.Json.stringify(result));
		}
		#end
	}

	public function testCopyFailureRestoresParentAndAllowsRetry():Void
	{
		#if (js && html5)
		for (api in ["webgl", "webgl2"])
		{
			var canvas = js.Browser.document.createCanvasElement(); canvas.width = 32; canvas.height = 32;
			var native:Dynamic = canvas.getContext(api);
			if (native == null) { Assert.pass(); continue; }
			var previous = GL.context; GL.context = cast native;
			var failures:Array<String> = [], executed = 0;
			for (spec in [
				{source:1, destination:1, method:"clear"},
				{source:1, destination:1, method:"copyTexSubImage2D"},
				{source:2, destination:1, method:"blitFramebuffer"},
				{source:2, destination:1, method:"copyTexSubImage2D"},
				{source:1, destination:2, method:"blitFramebuffer"},
				{source:2, destination:2, method:"copyTexSubImage2D"}
			])
			{
				if ((spec.source > 1 || spec.destination > 1) && api != "webgl2") continue;
				var context = new GLRenderContext(); context.getMaxBatchTextureSlots();
				if ((spec.source > 1 || spec.destination > 1) && context.resolveRequestedRenderTargetSamples(2) < 2) { context.dispose(); continue; }
				var parent = new RenderTexture(null, 16, 16, true, true, 1, spec.source);
				var destination = new RenderTexture(null, 8, 8, true, true, 1, spec.destination), quad = new Quad(16, 16, 0x55AA33);
				context.prepareTexture(destination);
				context.beginFrame(new Viewport(0, 0, 16, 16), new Matrix(), 0x2244CC, 1, true, parent.renderTarget);
				context.pushClipRect(new Rectangle(2, 2, 10, 10));
				var draw = GL.getParameter(GL.FRAMEBUFFER_BINDING), read = api == "webgl2" ? GL.createFramebuffer() : null;
				if (read != null) GL.bindFramebuffer(GL.READ_FRAMEBUFFER, read);
				var original:Dynamic = Reflect.field(native, spec.method), injected:Dynamic = {message:"Injected backdrop-copy failure"}, triggered = false;
				Reflect.setField(native, spec.method, Reflect.makeVarArgs(function(args:Array<Dynamic>):Dynamic {
					if (!triggered) { triggered = true; throw injected; }
					return Reflect.callMethod(native, original, args);
				}));
				var caught:Dynamic = null;
				try context.copyCurrentRenderTargetToTexture(destination, new Rectangle(2, 2, 8, 8)) catch (error:Dynamic) caught = error;
				Reflect.setField(native, spec.method, original); executed++;
				function check(ok:Bool, detail:String):Void { if (!ok && failures.length < 30) failures.push(api + ":" + spec.source + "/" + spec.destination + ":" + spec.method + " " + detail); }
				check(triggered && caught == injected, "original failure propagated");
				check(GL.getParameter(GL.FRAMEBUFFER_BINDING) == draw && context.currentFramebuffer == draw, "draw binding/cache restored");
				if (read != null) check(GL.getParameter(GL.READ_FRAMEBUFFER_BINDING) == read, "independent read binding restored");
				check(context.frameStateStack.length == 1 && context.clipStateStack.length == 1 && context.isFrameActive(), "parent scope restored");
				check(context.currentRenderTargetHandle == context.renderTargetHandles.get(parent.renderTarget), "parent target identity restored");
				check(GL.isEnabled(GL.SCISSOR_TEST) && context.currentScissorWidth == 10, "parent clip restored");
				if (spec.method == "blitFramebuffer") {
					var failedTarget = spec.destination > 1 ? destination : parent;
					check(context.renderTargetHandles.get(failedTarget.renderTarget).resolveDirty, "failed resolve stays dirty until retry");
				}
				// Recover the pre-fix control's leaked destination scope before continuing.
				while (context.frameStateStack.length > 1) context.popRenderTarget();
				context.copyCurrentRenderTargetToTexture(destination, new Rectangle(2, 2, 8, 8));
				var pixels = context.captureRenderTarget(destination.renderTarget);
				check(pixels.getPixel32(1, 1) == 0xFF2244CC, "retry has correct pixels"); pixels.dispose();
				context.drawFastQuadMesh(quad, new Matrix(), 1); context.endFrame();
				pixels = context.captureRenderTarget(parent.renderTarget);
				check(pixels.getPixel32(4, 4) == 0xFF55AA33 && pixels.getPixel32(0, 0) == 0xFF2244CC, "parent clipped drawing resumes"); pixels.dispose();
				check(GL.getError() == GL.NO_ERROR, "no GL errors after retry");
				context.dispose(); parent.dispose(); destination.dispose(); quad.dispose(); if (read != null) GL.deleteFramebuffer(read);
			}
			GL.context = previous; trace("Backdrop copy failures: " + api + " / " + executed + " cases");
			Assert.equals(0, failures.length, failures.join("\n"));
		}
		#end
	}
}
