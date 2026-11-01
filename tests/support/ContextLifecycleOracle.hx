package support;

import gx.GraphaxeConfig;
import gx._internal.lime.GraphaxeApplication;
import gx._internal.lime.rendering.GLRenderContext;
import gx._internal.lime.rendering.GLRenderDevice;
import gx.display.CacheMode;
import gx.display.Image;
import gx.display.Quad;
import gx.display.Sprite;
import gx.runtime.GraphaxeRuntime;
import gx.runtime.Window;
import gx.text.TextField;
import gx.text.TextFormat;
import gx.textures.RenderTexture;
import gx.textures.Texture;
import lime.graphics.opengl.GL;

/** Host lifecycle regression on a live native context, not physical device loss. */
@:access(gx._internal.lime.GraphaxeApplication)
@:access(gx._internal.lime.rendering.GLRenderDevice)
@:access(gx.runtime.GraphaxeRuntime)
@:access(gx.runtime.Window)
class ContextLifecycleOracle {
	public static function run(host:GLRenderContext):Dynamic {
		var checks = 0, errors:Array<String> = [];
		function check(ok:Bool, message:String):Void {checks++;if (!ok) errors.push(message);}
		var previousRuntime = GraphaxeRuntime.current, previousWindow = Window.current;
		var context = new GLRenderContext(), root = new Sprite();
		var runtime = new GraphaxeRuntime(new GraphaxeConfig(96, 64), function() return root, context);
		var app = Type.createEmptyInstance(GraphaxeApplication), device = new GLRenderDevice();
		app.runtime = runtime;app.device = device;device.renderContext = context;
		var window = Type.createEmptyInstance(Window);window.runtime = runtime;window.device = device;
		var texture = Texture.fromColor(16, 16, 0x66AA33);root.addChild(new Image(texture));
		var cached = new Sprite();cached.x = 24;cached.cacheMode = CacheMode.SOURCE;cached.addChild(new Quad(16, 16, 0x3355CC));root.addChild(cached);
		var text = new TextField(90, 24, "Recover 123", new TextFormat("Arial", 16, 0xFFFFFF));text.y = 24;root.addChild(text);
		var target = new RenderTexture(runtime, 96, 64, true, false, 1), baseline:gx.display.BitmapData = null;
		runtime.addEventListener(gx.events.UncaughtErrorEvent.UNCAUGHT_ERROR, function(event:gx.events.UncaughtErrorEvent) {
			event.handle();errors.push(event.error.details());
		});
		function draw():gx.display.BitmapData {runtime.renderToTexture(target, root, null, 1, true, 0x112233, 1);return context.captureRenderTarget(target.renderTarget);}
		try {
			baseline = draw();check(baseline.getPixel32(8, 8) == 0xFF66AA33 && baseline.getPixel32(32, 8) == 0xFF3355CC, "Fixture pixels");
			for (cycle in 0...3) {
				var generation = context.getTextureGeneration(), frame = runtime.renderFrameIndex;
				runtime.beginRenderTextureBundle(target);runtime.drawToRenderTextureBundle(target, root);
				if (cycle == 1) window.onWindowRenderContextLost();else app.onRenderContextLost();
				runtime.suspendContext();
				check(runtime.contextLost && !runtime.needsFrame() && !runtime.isRenderScopeActive(), "Loss suspends presentations and abandons scopes");
				check(runtime.getTextureGenerationContext() == null && runtime.getGLManagedDrawContext() == null && runtime.getGLInstancingContext() == null, "Loss hides GPU adapters");
				check(runtime.prepareTexture(texture) == null && runtime.capture() == null, "Loss rejects preparation and capture");
				check(!runtime.supportsTextureArrays() && !runtime.supportsParticleInstancing(), "Loss does not probe GPU capabilities");
				runtime.render();runtime.renderToTexture(target, root);runtime.clearRenderTextureInline(target);runtime.primeGraphicsCapabilities();
				check(runtime.renderFrameIndex == frame, "Loss performs no presentation");
				check(runtime.renderTextureBundleStack.length == 0 && !runtime.pendingRenderTextureBundleRestore, "Old bundles cannot resume after loss");
				if (cycle == 1) window.onWindowRenderContextRestored(null);else app.onRenderContextRestored(null);
				check(!runtime.contextLost && !runtime.faulted, "Restore makes the runtime usable");
				check(context.getTextureGeneration() == generation + 1, "Restore advances exactly one generation");
				var pixels = draw(), differences = 0;
				for (y in 0...64) for (x in 0...96) if (pixels.getPixel32(x, y) != baseline.getPixel32(x, y)) differences++;
				pixels.dispose();check(differences == 0, "Restored texture, source cache and glyph pixels");
				check(GL.getError() == GL.NO_ERROR, "Restored GL state is clean");
			}
		} catch (error:Dynamic) errors.push(Std.string(error) + haxe.CallStack.toString(haxe.CallStack.exceptionStack()));
		target.dispose();texture.dispose();runtime.dispose();device.dispose();if (baseline != null) baseline.dispose();
		Window.current = previousWindow;GraphaxeRuntime.__setCurrentRuntime(previousRuntime);host.invalidateRenderStateCache();
		return {success:errors.length == 0, assertions:checks, errors:errors, cycles:3, physicalContextLoss:false};
	}
}
