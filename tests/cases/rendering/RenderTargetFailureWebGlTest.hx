package cases.rendering;

import gx._internal.lime.rendering.GLRenderContext;
import gx.display.Quad;
import gx.display.Image;
import gx.math.Matrix;
import gx.math.Rectangle;
import gx.rendering.RenderTarget;
import gx.runtime.Viewport;
import gx.textures.RenderTexture;
import gx.textures.Texture;
import lime.graphics.opengl.GL;
import utest.Assert;
import utest.Test;

/** Failure injection wraps real WebGL calls, never the GX allocation implementation. */
@:access(lime.graphics.opengl.GL)
@:access(gx._internal.lime.rendering.GLRenderContext)
@:access(gx.rendering.RenderTarget)
@:access(gx.textures.TextureData)
class RenderTargetFailureWebGlTest extends Test
{
	public function testAllocationRollbackAndRetry():Void
	{
		#if (js && html5)
		for (api in ["webgl", "webgl2"])
		{
			var canvas = js.Browser.document.createCanvasElement(); canvas.width = 32; canvas.height = 32;
			var native:Dynamic = canvas.getContext(api);
			if (native == null) { trace("Skipping target allocation failures: " + api + " unavailable"); Assert.pass(); continue; }
			var previous = GL.context; GL.context = cast native;
			var failures:Array<String> = [];
			var executed = 0;
			for (spec in [
				{method:"createTexture", call:1, samples:1, nullResult:true},
				{method:"texImage2D", call:1, samples:1, nullResult:false},
				{method:"createFramebuffer", call:1, samples:1, nullResult:true},
				{method:"createRenderbuffer", call:1, samples:1, nullResult:true},
				{method:"renderbufferStorage", call:1, samples:1, nullResult:false},
				{method:"checkFramebufferStatus", call:1, samples:1, nullResult:false},
				{method:"createFramebuffer", call:2, samples:2, nullResult:true},
				{method:"checkFramebufferStatus", call:1, samples:2, nullResult:false},
				{method:"createRenderbuffer", call:1, samples:2, nullResult:true},
				{method:"renderbufferStorageMultisample", call:1, samples:2, nullResult:false},
				{method:"createRenderbuffer", call:2, samples:2, nullResult:true},
				{method:"renderbufferStorageMultisample", call:2, samples:2, nullResult:false},
				{method:"checkFramebufferStatus", call:2, samples:2, nullResult:false}
			])
			{
				if (spec.samples > 1 && api != "webgl2") continue;
				var context = new GLRenderContext(), parent = new RenderTexture(null, 16, 16, true, true, 1);
				var failed = new RenderTexture(null, 16, 16, true, true, 1, spec.samples), quad = new Quad(16, 16, 0xAA2244);
				context.getMaxBatchTextureSlots();
				if (spec.samples > 1 && context.resolveRequestedRenderTargetSamples(spec.samples) < 2) { context.dispose(); parent.dispose(); failed.dispose(); quad.dispose(); continue; }
				executed++;
				var source = Texture.fromColor(4, 4, 0x2277DD), image = new Image(source), imageTransform = new Matrix(1, 0, 0, 1, 5, 5);
				context.beginFrame(new Viewport(0, 0, 16, 16), new Matrix(), 0x112233, 1, true, parent.renderTarget);
				context.drawFastQuadMesh(quad, new Matrix(), 1);
				context.drawFastQuadMesh(image, imageTransform, 1);
				context.pushClipRect(new Rectangle(2, 2, 10, 10));
				var framebuffer = GL.getParameter(GL.FRAMEBUFFER_BINDING), sentinel = GL.createRenderbuffer(); GL.bindRenderbuffer(GL.RENDERBUFFER, sentinel);
				var readFramebuffer:Dynamic = null;
				if (api == "webgl2") { readFramebuffer = GL.createFramebuffer(); GL.bindFramebuffer(GL.READ_FRAMEBUFFER, readFramebuffer); }
				var stack = context.frameStateStack.length, clip = context.clipStateStack.length, memory = context.getTextureMemoryStats().totalBytes;
				var uploads = context.getTextureUploadCount(), fixture = new TargetFailureCalls(native, spec.method, spec.call, spec.nullResult);
				var label = api + ":" + spec.method + ":" + spec.call + ":" + spec.samples;
				function check(ok:Bool, detail:String):Void { if (!ok && failures.length < 30) failures.push(label + " " + detail); }
				var threw = false;
				try context.pushRenderTarget(failed.renderTarget, new Viewport(0, 0, 16, 16), 0, 1, true) catch (_:Dynamic) threw = true;
				fixture.restore();
				check(threw && fixture.triggered, "injected failure must reach the allocation path");
				check(fixture.allReleased(), "all newly created native objects must be deleted exactly once");
				check(GL.getParameter(GL.FRAMEBUFFER_BINDING) == framebuffer && context.currentFramebuffer == framebuffer, "framebuffer binding/cache restored");
				check(GL.getParameter(GL.RENDERBUFFER_BINDING) == sentinel, "previous renderbuffer binding restored");
				if (api == "webgl2") check(GL.getParameter(GL.READ_FRAMEBUFFER_BINDING) == readFramebuffer, "separate read framebuffer restored");
				check(context.frameStateStack.length == stack && context.clipStateStack.length == clip, "failed push cannot add a target or clip frame");
				check(!context.renderTargetHandles.exists(failed.renderTarget) && failed.renderTarget.__nativeHandle == null, "failed target is not published");
				check(failed.data.__textureHandle == null && (failed.data.__contexts == null || !failed.data.__contexts.exists(context)), "failed target texture is not registered");
				check(context.getTextureMemoryStats().totalBytes == memory && context.getTextureUploadCount() == uploads, "failure adds no memory/upload accounting");
				check(context.currentScissorEnabled && context.currentScissorWidth == 10, "existing parent clip remains active");
				// The caller must not need an extra pop or endFrame to repair a failed push.
				quad.color = 0x55AA33;
				context.drawFastQuadMesh(quad, new Matrix(), 1);
				context.drawFastQuadMesh(image, imageTransform, 1);
				context.ensureRenderTarget(failed.renderTarget);
				if (api == "webgl2") check(GL.getParameter(GL.READ_FRAMEBUFFER_BINDING) == readFramebuffer, "successful allocation preserves separate read framebuffer");
				context.pushRenderTarget(failed.renderTarget, new Viewport(0, 0, 16, 16), 0x336699, 1, true);
				context.popRenderTarget();
				check(context.frameStateStack.length == stack, "retry succeeds with one balanced pop");
				check(GL.getParameter(GL.RENDERBUFFER_BINDING) == sentinel, "successful allocation also preserves renderbuffer binding");
				context.endFrame();
				var pixels = context.captureRenderTarget(failed.renderTarget);
				check(pixels.getPixel32(4, 4) == 0xFF336699, "retry renders/resolves expected pixels"); pixels.dispose();
				pixels = context.captureRenderTarget(parent.renderTarget);
				check(pixels.getPixel32(4, 4) == 0xFF55AA33 && pixels.getPixel32(0, 0) == 0xFFAA2244 && pixels.getPixel32(6, 6) == 0xFF2277DD, "parent solid/textured drawing resumes with its original clip"); pixels.dispose();
				check(GL.getError() == GL.NO_ERROR, "failure and retry leave no GL error");
				// Leaked objects from the pre-fix control must not contaminate later cases.
				fixture.releaseRemaining();
				while (GL.getError() != GL.NO_ERROR) {}
				GL.bindRenderbuffer(GL.RENDERBUFFER, null); GL.deleteRenderbuffer(sentinel);
				if (readFramebuffer != null) GL.deleteFramebuffer(readFramebuffer);
				context.dispose(); parent.dispose(); failed.dispose(); quad.dispose(); image.dispose(); source.dispose();
			}
			GL.context = previous;
			trace("Render target failure injection: " + api + " / " + executed + " cases");
			Assert.equals(0, failures.length, failures.join("\n"));
		}
		#end
	}

	public function testFailedFrameAndStandalonePassRemainInactive():Void
	{
		#if (js && html5)
		for (api in ["webgl", "webgl2"]) for (offscreen in [false, true])
		{
			var canvas = js.Browser.document.createCanvasElement(); canvas.width = 32; canvas.height = 32;
			var native:Dynamic = canvas.getContext(api);
			if (native == null) { Assert.pass(); continue; }
			var previous = GL.context; GL.context = cast native;
			var context = new GLRenderContext(), target = new RenderTexture(null, 16, 16, true, true, 1);
			context.getMaxBatchTextureSlots();
			var fixture = new TargetFailureCalls(native, "checkFramebufferStatus", 1, false), threw = false;
			try {
				if (offscreen) context.beginOffscreenPass(new Viewport(0, 0, 16, 16), 0, 1, true, target.renderTarget);
				else context.beginFrame(new Viewport(0, 0, 16, 16), new Matrix(), 0, 1, true, target.renderTarget);
			} catch (_:Dynamic) threw = true;
			fixture.restore();
			Assert.isTrue(threw && fixture.triggered, "Real allocation failure was exercised");
			Assert.isFalse(context.isFrameActive(), "A failed allocation cannot leave a main/offscreen scope active");
			Assert.equals(0, context.frameStateStack.length);
			Assert.isTrue(fixture.allReleased());
			context.beginFrame(new Viewport(0, 0, 16, 16), new Matrix(), 0x669933, 1, true, target.renderTarget);
			context.endFrame(); var pixels = context.captureRenderTarget(target.renderTarget);
			Assert.equals(0xFF669933, pixels.getPixel32(2, 2)); pixels.dispose();
			fixture.releaseRemaining(); context.dispose(); target.dispose(); GL.context = previous;
		}
		#end
	}
	public function testRealIncompleteTargets():Void
	{
		#if (js && html5)
		for (api in ["webgl", "webgl2"]) {
			var canvas = js.Browser.document.createCanvasElement(); canvas.width = 32; canvas.height = 32;
			var native:Dynamic = canvas.getContext(api);
			if (native == null) { Assert.pass(); continue; }
			var previous = GL.context; GL.context = cast native; var context = new GLRenderContext();
			var result = support.RenderTargetFailureOracle.run(context); context.dispose(); GL.context = previous;
			Assert.isTrue(result.success, haxe.Json.stringify(result));
		}
		#end
	}
}

#if (js && html5)
private class TargetFailureCalls
{
	var native:Dynamic;
	var originals:Map<String, Dynamic> = [];
	var made:Map<String, Array<Dynamic>> = [];
	var deleted:Map<String, Array<Dynamic>> = [];
	public var triggered = false;
	public function new(native:Dynamic, failMethod:String, failCall:Int, nullResult:Bool)
	{
		this.native = native;
		var count = 0;
		for (name in ["createTexture", "deleteTexture", "createFramebuffer", "deleteFramebuffer", "createRenderbuffer", "deleteRenderbuffer",
			"texImage2D", "renderbufferStorage", "renderbufferStorageMultisample", "checkFramebufferStatus"])
		{
			var original:Dynamic = Reflect.field(native, name); if (original == null) continue;
			originals.set(name, original);
			Reflect.setField(native, name, Reflect.makeVarArgs(function(args:Array<Dynamic>):Dynamic {
				if (name == failMethod && ++count == failCall) {
					triggered = true;
					if (nullResult) return null;
					if (name == "checkFramebufferStatus") return GL.FRAMEBUFFER_INCOMPLETE_ATTACHMENT;
					throw "Injected target allocation failure";
				}
				var result:Dynamic = Reflect.callMethod(native, original, args);
				if (StringTools.startsWith(name, "create") && result != null) record(made, name.substr(6), result);
				if (StringTools.startsWith(name, "delete") && args[0] != null) record(deleted, name.substr(6), args[0]);
				return result;
			}));
		}
	}
	function record(map:Map<String, Array<Dynamic>>, kind:String, value:Dynamic):Void {
		if (!map.exists(kind)) map.set(kind, []); map.get(kind).push(value);
	}
	public function restore():Void for (name => original in originals) Reflect.setField(native, name, original);
	public function allReleased():Bool {
		for (kind => objects in made) {
			var released = deleted.get(kind); if (released == null || released.length != objects.length) return false;
			for (object in objects) if (released.indexOf(object) < 0) return false;
		}
		return true;
	}
	public function releaseRemaining():Void {
		for (kind => objects in made) for (object in objects)
			if (!deleted.exists(kind) || deleted.get(kind).indexOf(object) < 0) Reflect.callMethod(native, originals.get("delete" + kind), [object]);
	}
}
#end
