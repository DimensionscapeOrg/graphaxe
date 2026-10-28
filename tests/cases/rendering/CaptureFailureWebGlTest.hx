package cases.rendering;

import gx._internal.lime.rendering.GLRenderContext;
import gx.display.Quad;
import gx.math.Matrix;
import gx.math.Rectangle;
import gx.runtime.Viewport;
import gx.textures.RenderTexture;
import gx.textures.Texture;
import lime.graphics.opengl.GL;
import utest.Assert;
import utest.Test;

/** Inject faults at real WebGL entry points, not at GX's capture implementation. */
@:access(lime.graphics.opengl.GL)
@:access(gx._internal.lime.rendering.GLRenderContext)
class CaptureFailureWebGlTest extends Test
{
	public function testRealReadbackStateAndOrientation():Void
	{
		#if (js && html5)
		for (api in ["webgl", "webgl2"]) {
			var canvas = js.Browser.document.createCanvasElement(); canvas.width = 32; canvas.height = 32;
			var native:Dynamic = canvas.getContext(api);
			if (native == null) { Assert.pass(); continue; }
			var previous = GL.context; GL.context = cast native; var context = new GLRenderContext();
			var result = support.CaptureStateOracle.run(context); context.dispose(); GL.context = previous;
			Assert.isTrue(result.success, haxe.Json.stringify(result));
		}
		#end
	}

	public function testCaptureRestoresStateAndRetiresTemporaryFramebuffers():Void
	{
		#if (js && html5)
		for (api in ["webgl", "webgl2"])
		{
			var canvas = js.Browser.document.createCanvasElement(); canvas.width = 32; canvas.height = 32;
			var native:Dynamic = canvas.getContext(api);
			if (native == null) { trace("Skipping capture failures: " + api + " unavailable"); Assert.pass(); continue; }
			var previous = GL.context; GL.context = cast native;
			var failures:Array<String> = [], executed = 0;
			for (spec in [
				{texture:true, samples:1, method:"createFramebuffer", result:"null"},
				{texture:true, samples:1, method:"framebufferTexture2D", result:"throw"},
				{texture:true, samples:1, method:"checkFramebufferStatus", result:"throw"},
				{texture:true, samples:1, method:"checkFramebufferStatus", result:"incomplete"},
				{texture:true, samples:1, method:"readPixels", result:"throw"},
				{texture:true, samples:1, method:"", result:"success"},
				{texture:false, samples:1, method:"readPixels", result:"throw"},
				{texture:false, samples:1, method:"", result:"success"},
				{texture:false, samples:2, method:"blitFramebuffer", result:"throw"},
				{texture:false, samples:2, method:"readPixels", result:"throw"},
				{texture:false, samples:2, method:"", result:"success"}
			])
			{
				if (spec.samples > 1 && api != "webgl2") continue;
				var context = new GLRenderContext(); context.getMaxBatchTextureSlots();
				if (spec.samples > 1 && context.resolveRequestedRenderTargetSamples(2) < 2) { context.dispose(); continue; }
				var parent = new RenderTexture(null, 16, 16, true, true, 1);
				var target = new RenderTexture(null, 16, 16, true, true, 1, spec.samples);
				var source = Texture.fromColor(4, 4, 0x2277DD), quad = new Quad(16, 16, 0x55AA33);
				// Allocate/upload before injection so each fault belongs to capture/resolve.
				context.uploadTexture(source.data);
				context.beginFrame(new Viewport(0, 0, 16, 16), new Matrix(), 0x336699, 1, true, target.renderTarget);
				context.endFrame();
				context.beginFrame(new Viewport(0, 0, 16, 16), new Matrix(), 0x112233, 1, true, parent.renderTarget);
				context.pushClipRect(new Rectangle(2, 2, 10, 10));
				// Re-resolve the valid MSAA contents during capture, not endFrame above.
				if (spec.samples > 1) context.renderTargetHandles.get(target.renderTarget).resolveDirty = true;
				var framebuffer = GL.getParameter(GL.FRAMEBUFFER_BINDING);
				var readFramebuffer = api == "webgl2" ? GL.createFramebuffer() : null;
				if (readFramebuffer != null) GL.bindFramebuffer(GL.READ_FRAMEBUFFER, readFramebuffer);
				var stack = context.frameStateStack.length, clips = context.clipStateStack.length;
				var fixture = new CaptureCalls(native, spec.method, spec.result), caught:Dynamic = null;
				try {
					var pixels = spec.texture ? context.captureTextureData(source.data) : context.captureRenderTarget(target.renderTarget);
					pixels.dispose();
				} catch (error:Dynamic) caught = error;
				fixture.restore(); executed++;
				var label = api + ":" + (spec.texture ? "texture" : "target") + ":" + spec.samples + ":" + spec.method;
				function check(ok:Bool, detail:String):Void { if (!ok && failures.length < 40) failures.push(label + " " + detail); }
				check(spec.result == "success" ? caught == null : caught != null && fixture.triggered, "expected fault/success reached");
				if (spec.result == "throw") check(caught == fixture.error, "original exception preserved");
				check(fixture.created.length == fixture.deleted.length, "temporary framebuffers released exactly once");
				for (fbo in fixture.created) check(fixture.deleted.indexOf(fbo) >= 0, "created framebuffer retired");
				check(GL.getParameter(GL.FRAMEBUFFER_BINDING) == framebuffer && context.currentFramebuffer == framebuffer, "draw binding and cache restored");
				if (readFramebuffer != null) check(GL.getParameter(GL.READ_FRAMEBUFFER_BINDING) == readFramebuffer, "separate read binding restored");
				check(context.frameStateStack.length == stack && context.clipStateStack.length == clips && context.isFrameActive(), "scope stacks unchanged");
				check(GL.isEnabled(GL.SCISSOR_TEST) && context.currentScissorEnabled && context.currentScissorWidth == 10, "parent scissor remains active");
				if (spec.method == "blitFramebuffer") check(context.renderTargetHandles.get(target.renderTarget).resolveDirty, "failed resolve remains dirty for retry");
				// Retry while the parent is still active; drawing must not require state invalidation.
				var pixels = spec.texture ? context.captureTextureData(source.data) : context.captureRenderTarget(target.renderTarget);
				check(pixels.getPixel32(1, 1) == (spec.texture ? 0xFF2277DD : 0xFF336699), "retry reads expected pixels"); pixels.dispose();
				context.drawFastQuadMesh(quad, new Matrix(), 1); context.endFrame();
				pixels = context.captureRenderTarget(parent.renderTarget);
				check(pixels.getPixel32(4, 4) == 0xFF55AA33 && pixels.getPixel32(0, 0) == 0xFF112233, "parent drawing retains clip"); pixels.dispose();
				check(GL.getError() == GL.NO_ERROR, "no GL errors after retry");
				for (fbo in fixture.created) if (fixture.deleted.indexOf(fbo) < 0) GL.deleteFramebuffer(fbo);
				if (readFramebuffer != null) GL.deleteFramebuffer(readFramebuffer);
				context.dispose(); parent.dispose(); target.dispose(); source.dispose(); quad.dispose();
				while (GL.getError() != GL.NO_ERROR) {}
			}
			GL.context = previous;
			trace("Capture failure injection: " + api + " / " + executed + " cases");
			Assert.equals(0, failures.length, failures.join("\n"));
		}
		#end
	}
}

#if (js && html5)
private class CaptureCalls
{
	var native:Dynamic;
	var originals:Map<String, Dynamic> = [];
	public var created:Array<Dynamic> = [];
	public var deleted:Array<Dynamic> = [];
	public var triggered = false;
	public var error:Dynamic = {message:"Injected readback failure"};
	public function new(native:Dynamic, method:String, result:String)
	{
		this.native = native;
		for (name in ["createFramebuffer", "deleteFramebuffer", "framebufferTexture2D", "checkFramebufferStatus", "readPixels", "blitFramebuffer"])
		{
			var original:Dynamic = Reflect.field(native, name); if (original == null) continue;
			originals.set(name, original);
			Reflect.setField(native, name, Reflect.makeVarArgs(function(args:Array<Dynamic>):Dynamic {
				if (name == method && !triggered) {
					triggered = true;
					if (result == "null") return null;
					if (result == "incomplete") return GL.FRAMEBUFFER_INCOMPLETE_ATTACHMENT;
					throw error;
				}
				var value:Dynamic = Reflect.callMethod(native, original, args);
				if (name == "createFramebuffer" && value != null) created.push(value);
				if (name == "deleteFramebuffer") deleted.push(args[0]);
				return value;
			}));
		}
	}
	public function restore():Void for (name => original in originals) Reflect.setField(native, name, original);
}
#end
