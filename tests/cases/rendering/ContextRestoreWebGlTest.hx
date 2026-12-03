package cases.rendering;

import gx.GraphaxeConfig;
import gx._internal.lime.GraphaxeApplication;
import gx._internal.lime.rendering.GLRenderContext;
import gx._internal.lime.rendering.GLRenderDevice;
import gx.display.BitmapData;
import gx.display.CacheMode;
import gx.display.Canvas;
import gx.display.Image;
import gx.display.Quad;
import gx.display.Sprite;
import gx.runtime.GraphaxeRuntime;
import gx.text.TextField;
import gx.text.TextFormat;
import gx.textures.RenderTexture;
import gx.textures.Texture;
import lime.graphics.opengl.GL;
import utest.Assert;
import utest.Async;
import utest.Test;

/** Real browser context loss, not just an incremented renderer generation. */
@:access(lime.graphics.opengl.GL)
@:access(gx._internal.lime.GraphaxeApplication)
@:access(gx._internal.lime.rendering.GLRenderDevice)
class ContextRestoreWebGlTest extends Test {
	public function extendScene(runtime:GraphaxeRuntime, root:Sprite):Void->Void return function() {};
	public function checkLost(runtime:GraphaxeRuntime):Void {}
	public function checkRestored(runtime:GraphaxeRuntime):Void {}
	@:timeout(15000)
	public function testWebGl1(async:Async):Void run("webgl", async);
	@:timeout(15000)
	public function testWebGl2(async:Async):Void run("webgl2", async);

	function run(api:String, async:Async):Void {
		#if (js && html5)
		var canvas = js.Browser.document.createCanvasElement();canvas.width = 96;canvas.height = 64;
		var native:Dynamic = canvas.getContext(api), previous = GL.context;
		var previousRuntime = GraphaxeRuntime.current;
		if (native == null) {Assert.pass();async.done();return;}
		var extension:Dynamic = native.getExtension("WEBGL_lose_context");
		if (extension == null) {Assert.pass();async.done();return;}
		GL.context = cast native;
		var context = new GLRenderContext(), root = new Sprite();
		var runtime = new GraphaxeRuntime(new GraphaxeConfig(96, 64), function() return root, context);
		var host = Type.createEmptyInstance(GraphaxeApplication), device = new GLRenderDevice();
		device.renderContext = context;host.runtime = runtime;host.device = device;
		var texture = Texture.fromColor(16, 16, 0x66AA33), image = new Image(texture);
		root.addChild(image);
		var cached = new Sprite();cached.x = 24;cached.cacheMode = CacheMode.SOURCE;
		cached.addChild(new Quad(16, 16, 0x3355CC));root.addChild(cached);
		var text = new TextField(90, 24, "Recover 123", new TextFormat("Arial", 16, 0xFFFFFF));text.y = 24;root.addChild(text);
		var vector = new Canvas();vector.x = 72;
		vector.graphics.beginFill(0xAA5533).drawRect(0, 0, 16, 16).endFill();root.addChild(vector);
		var cleanupExtra = extendScene(runtime, root);
		var target = new RenderTexture(null, 96, 64, true, false, 1);
		var baseline:BitmapData = null, cycle = 0, generation = 0, finished = false;
		function draw():BitmapData {
			runtime.render();
			runtime.renderToTexture(target, root, null, 1, true, 0x112233, 1);
			return context.captureRenderTarget(target.renderTarget);
		}
		function finish():Void {
			if (finished) return;finished = true;
			cleanupExtra();target.dispose();texture.dispose();runtime.dispose();device.dispose();
			if (baseline != null) baseline.dispose();
			@:privateAccess GraphaxeRuntime.__setCurrentRuntime(previousRuntime);
			GL.context = previous;async.done();
		}
		function fail(error:Dynamic):Void {Assert.fail(api + ": " + Std.string(error));finish();}
		canvas.addEventListener("webglcontextlost", function(event:js.html.Event) {
			// A browser keeps so many contexts and takes the oldest away, which can be this one in the middle of another test
			if (finished) return;
			event.preventDefault();GL.context = cast native;
			try {
				host.onRenderContextLost();
				host.onRenderContextLost(); // duplicate loss signals must not retire a generation twice
				Assert.isTrue(native.isContextLost(), api + ": genuine context loss");
				Assert.isTrue(runtime.contextLost);
				Assert.isNull(runtime.getTextureGenerationContext());
				Assert.isNull(runtime.prepareTexture(texture));
				Assert.isNull(runtime.capture());
				Assert.isFalse(runtime.needsFrame());
				checkLost(runtime);
				var before = runtime.renderFrameIndex;
				runtime.render();
				runtime.renderToTexture(target, root);
				runtime.primeGraphicsCapabilities();
				Assert.equals(before, runtime.renderFrameIndex, api + ": no rendering while lost");
				haxe.Timer.delay(function() extension.restoreContext(), 10);
			} catch (error:Dynamic) fail(error);
		});
		canvas.addEventListener("webglcontextrestored", function(_:js.html.Event) {
			if (finished) return;
			GL.context = cast native;
			try {
				var originals:Map<String, Dynamic> = [], restoreErrors:Array<String> = [];
				for (name in ["getParameter", "deleteProgram", "deleteTexture", "deleteBuffer", "deleteFramebuffer", "deleteRenderbuffer", "bindFramebuffer", "bindBuffer", "bindTexture", "activeTexture", "getVertexAttrib", "disableVertexAttribArray", "getExtension"]) {
					var original:Dynamic = Reflect.field(native, name);originals.set(name, original);
					Reflect.setField(native, name, Reflect.makeVarArgs(function(args:Array<Dynamic>):Dynamic {
						var result = Reflect.callMethod(native, original, args), error = native.getError();
						if (error != 0) restoreErrors.push(name + "(" + Std.string(args[0]) + "): " + error);
						return result;
					}));
				}
				host.onRenderContextRestored(null);
				for (name => original in originals) Reflect.setField(native, name, original);
				Assert.equals(0, restoreErrors.length, api + ": no invalid operations during restoration " + restoreErrors.join(", "));
				Assert.isFalse(runtime.faulted, api + ": restore is not fatal");
				Assert.equals(generation + 1, context.getTextureGeneration(), api + ": one invalidation per restore");
				var pixels = draw(), differences = 0;
				checkRestored(runtime);
				for (y in 0...64) for (x in 0...96) if (pixels.getPixel32(x, y) != baseline.getPixel32(x, y)) differences++;
				trace(api + ": cycle " + cycle + " mismatched pixels " + differences + ", image " + StringTools.hex(pixels.getPixel32(8, 8)) + ", cache " + StringTools.hex(pixels.getPixel32(32, 8)));
				pixels.dispose();Assert.equals(0, differences, api + ": texture, cached surface and text pixel parity");
				Assert.equals(GL.NO_ERROR, GL.getError(), api + ": clean restored GL state");
				cycle++;
				if (cycle == 3) {trace(api + ": three real loss/restore cycles");finish();}
				else {generation = context.getTextureGeneration();extension.loseContext();}
			} catch (error:Dynamic) fail(error);
		});
		try {
			var warm = draw();warm.dispose();
			baseline = draw();Assert.equals(0xFF66AA33, baseline.getPixel32(8, 8));
			Assert.equals(0xFFAA5533, baseline.getPixel32(80, 8));
			generation = context.getTextureGeneration();extension.loseContext();
		} catch (error:Dynamic) fail(error);
		#else
		Assert.pass();async.done();
		#end
	}
}
