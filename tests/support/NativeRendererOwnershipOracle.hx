package support;

#if (cpp && windows && graphaxe_video_playback_tests && lime_cffi && !macro)
import gx.GraphaxeConfig;
import gx._internal.lime.rendering.GLRenderContext;
import gx.rendering.GLResourceOwner;
import gx.display.CacheMode;
import gx.display.Image;
import gx.display.MeshBatch;
import gx.display.Quad;
import gx.display.Sprite;
import gx.runtime.GraphaxeRuntime;
import gx.runtime.Window;
import gx.text.TextField;
import gx.text.TextFormat;
import gx.textures.RenderTexture;
import gx.textures.Texture;
import gx.display._internal.GPUViewGLState;
import lime.graphics.opengl.GL;
import lime.graphics.opengl.GL.GLObject;
import lime.graphics.opengl.GL.GLObjectType;

/** GX renderer storage only; explicitly excludes external NanoVG/GXE/video owners. */
@:access(gx._internal.lime.rendering.GLRenderContext)
@:access(gx.rendering.GLResourceOwner)
@:access(gx.display.MeshBatch)
@:access(lime.graphics.opengl.GLObject)
@:access(lime.graphics.opengl.GL)
@:access(gx.runtime.GraphaxeRuntime)
@:access(gx.runtime.Window)
class NativeRendererOwnershipOracle {
	public static function run(host:GLRenderContext):Dynamic {
		return runExtended(host,null);
	}
	public static function runExtended(host:GLRenderContext,extendScene:(GraphaxeRuntime,Sprite,(Bool,String)->Void)->NativeOwnershipExtension):Dynamic {
		var errors:Array<String> = [], checks = 0, cycles = 0, reused = 0;
		function check(ok:Bool, label:String):Void {checks++;if (!ok) errors.push(label);}
		var previousRuntime = GraphaxeRuntime.current, previousWindow = Window.current;
		var saved = GPUViewGLState.capture(true);
		GL.clear(0);
		if (!NativeContextOwnershipOracle.beginContext()) throw "Cannot start isolated renderer context";
		// This runtime has no Lime window. Do not let runtime.window fall back
		// to the application's host and activate its different WGL namespace.
		Window.current=null;
		var context = new OwnedTestContext(), root = new Sprite();
		var runtime:GraphaxeRuntime = null, target:RenderTexture = null, texture:Texture = null;
		var baseline:gx.display.BitmapData = null;
		var sentinels = new GLResourceOwner();
		var extension:NativeOwnershipExtension=null;
		var types:Array<GLObjectType> = [BUFFER, TEXTURE, FRAMEBUFFER, RENDERBUFFER, PROGRAM, SHADER, VERTEX_ARRAY_OBJECT];
		try {
			// Reserve raw names ahead of the host's low-numbered live registrations.
			// These belong only to the isolated context and die with it.
			for (type in types) for (_ in 0...128) NativeContextOwnershipOracle.createRaw(type);
			runtime = new GraphaxeRuntime(new GraphaxeConfig(96, 64), function() return root, context);
			texture = Texture.fromColor(16, 16, 0x66AA33);root.addChild(new Image(texture));
			var cached = new Sprite();cached.x = 24;cached.cacheMode = CacheMode.SOURCE;
			cached.addChild(new Quad(16, 16, 0x3355CC));root.addChild(cached);
			var text = new TextField(90, 24, "Recover 123", new TextFormat("Arial", 16, 0xFFFFFF));text.y = 24;root.addChild(text);
			var mesh = new MeshBatch();mesh.batchable = false;mesh.x = 48;mesh.addMesh(new Quad(16, 16, 0xAA5533));root.addChild(mesh);
			if(extendScene!=null)extension=extendScene(runtime,root,check);
			target = new RenderTexture(runtime, 96, 64, true, false, 1);
			function draw():gx.display.BitmapData {
				if (extension != null && extension.prepareDraw != null) extension.prepareDraw();
				runtime.renderToTexture(target, root, null, 1, true, 0x112233, 1);
				var pixels = context.captureRenderTarget(target.renderTarget);
				if (extension != null && extension.afterDraw != null) extension.afterDraw(pixels);
				return pixels;
			}
			baseline = draw();
			if(extension!=null)extension.checkRendered(baseline);
			check(baseline.getPixel32(8, 8) == 0xFF66AA33 && baseline.getPixel32(32, 8) == 0xFF3355CC && baseline.getPixel32(56, 8) == 0xFFAA5533, "Baseline texture/cache/mesh pixels");
			var upload = Texture.fromColor(8, 8, 0x445566), count = context.resources.native.count;
			var gl = GL.context, fault = new UploadFaultContext(), rejected = false;
			GL.context = fault;
			try context.prepareTexture(upload) catch (_:Dynamic) rejected = true;
			GL.context = gl;
			check(rejected && context.resources.native.count == count && !context.textureHandles.exists(upload.data), "Failed upload retires its native allocation without publishing it");
			var failedObject:GLObject = fault.allocated;
			check(failedObject != null && failedObject.id == 0 && failedObject.ptr == null, "Failed upload leaves no live wrapper or finalizer");
			check(context.prepareTexture(upload) != null, "Failed texture upload can be retried");
			upload.dispose();
			check(context.resources.native.count == count, "Retried texture disposal restores ownership count");
			for (_ in 0...3) {
				var generation = context.getTextureGeneration();
				var old = [for (object in context.resources.native.snapshot()) {object:object, id:object.id, type:context.resources.native.typeOf(object)}];
				if(extension!=null)old=old.concat(extension.snapshot());
				var names = [for (entry in old) {id:entry.id, type:entry.type}];
				if (extension != null && extension.producerNames != null) names = names.concat(extension.producerNames());
				check(old.length > 8 && mesh._standaloneHandle.vertexBuffer != null, "Real renderer allocations are owned, including standalone geometry");
				check(NativeContextOwnershipOracle.destroyContext(), "Actual renderer context destroyed");
				runtime.suspendContext();runtime.suspendContext();
				if(extension!=null)extension.checkLost();
				check(context.resources.native.count == 0 && context.getTextureGeneration() == generation + 1, "Loss abandons every GX allocation once");
				for (entry in old) {
					check(entry.object.id == 0 && entry.object.ptr == null, "Old GX aliases are inert");
					check(NativeContextOwnershipOracle.registered(entry.id, entry.type) == null, "GX finalizer deregistered before replacement");
				}
				check(NativeContextOwnershipOracle.createContext(), "Replacement renderer context created");cycles++;
				// Occupy old GX names in the new context. Retiring aliases, restoring
				// caches and GC must never delete any of these unrelated new objects.
				for (type in types) {
					if (type == SHADER) continue; // Programs/shaders share a numeric namespace.
					var limit = 128;
					for (entry in names) if ((entry.type == type || (type == PROGRAM && entry.type == SHADER)) && entry.id > limit) limit = entry.id;
					var id = 0;
					for (_ in 0...8192) {
						var allocationType = type, expectedId = id + 1;
						if (type == PROGRAM) for (entry in names)
							if (entry.id == expectedId && entry.type == SHADER) allocationType = SHADER;
						id = NativeContextOwnershipOracle.createRaw(allocationType);
						if (type == PROGRAM && id != expectedId) throw "Driver did not reuse the shared program/shader namespace sequentially";
						if (id == 0 || id > limit) break;
						if (NativeContextOwnershipOracle.registered(id, allocationType) != null) continue;
						var object = GLObject.fromInt(allocationType, id);sentinels.native.add(allocationType, object);
						switch (type) {
							case BUFFER: GL.bindBuffer(GL.ARRAY_BUFFER, object);
							case TEXTURE: GL.bindTexture(GL.TEXTURE_2D, object);
							case FRAMEBUFFER: GL.bindFramebuffer(GL.FRAMEBUFFER, object);
							case RENDERBUFFER: GL.bindRenderbuffer(GL.RENDERBUFFER, object);
							case VERTEX_ARRAY_OBJECT: GL.bindVertexArray(object);
							default:
						}
						for (entry in names) if (entry.type == allocationType && entry.id == id) reused++;
					}
					if (id == 0 || id <= limit) throw "Could not reserve replacement sentinel names";
				}
				GL.bindVertexArray(null);GL.bindFramebuffer(GL.FRAMEBUFFER, null);GL.bindBuffer(GL.ARRAY_BUFFER, null);
				GL.bindTexture(GL.TEXTURE_2D, null);GL.bindRenderbuffer(GL.RENDERBUFFER, null);
				runtime.restoreContext();
				check(context.getTextureGeneration() == generation + 1, "Restore does not invalidate a second time");
				var pixels = draw(), differences = 0;
				for (y in 0...64) for (x in 0...96) if (pixels.getPixel32(x, y) != baseline.getPixel32(x, y)) differences++;
				pixels.dispose();check(differences == 0, "Texture/source-cache/glyph/standalone mesh pixel parity after actual recreation");
				if(extension!=null)extension.checkRestored();
				cpp.vm.Gc.run(true);cpp.vm.Gc.run(true);GL.clear(0);
				for (object in sentinels.native.snapshot()) {
					var type = sentinels.native.typeOf(object);
					check(NativeContextOwnershipOracle.registered(object.id, type) == object, "Reused sentinel registration survives restoration and GC");
					check(NativeContextOwnershipOracle.live(type, object.id), "Reused sentinel GPU storage survives restoration and GC");
				}
				check(GL.getError() == GL.NO_ERROR, "Restored GL has no errors");
				// Dispose/recreate the mesh while its renderer is live, not just at loss.
				var count = context.resources.native.count, vertex = mesh._standaloneHandle.vertexBuffer, index = mesh._standaloneHandle.indexBuffer;
				root.removeChild(mesh, true);
				check(context.resources.native.count == count - 2 && vertex.id == 0 && index.id == 0, "Mesh disposal retires both owned buffers immediately");
				mesh = new MeshBatch();mesh.batchable = false;mesh.x = 48;mesh.addMesh(new Quad(16, 16, 0xAA5533));root.addChild(mesh);
				var repaint = draw();repaint.dispose();
				sentinels.dispose();
			}
			// A live reset is not a lost namespace. External owners must delete
			// normally, detach listeners, then lazily adopt the new generation.
			if(extension!=null) {
				extension.snapshot();
				runtime.invalidateContext();extension.checkInvalidated();
				var pixels=draw(),differences=0;
				for(y in 0...64)for(x in 0...96)if(pixels.getPixel32(x,y)!=baseline.getPixel32(x,y))differences++;
				pixels.dispose();check(differences==0,"Live reset also preserves extended scene pixels");
				extension.checkRestored();
			}
			var remaining = context.resources.native.snapshot();
			if(extension!=null)remaining=remaining.concat([for(entry in extension.snapshot())entry.object]);
			runtime.dispose();runtime = null;
			context.dispose(); // The host/device, not the runtime, owns this context.
			if(extension!=null)extension.checkDisposed();
			check(context.resources.native.count == 0, "Normal device disposal releases every native name");
			for (object in remaining) check(object.id == 0 && object.ptr == null, "Normal disposal invalidates externally held aliases");
		} catch (error:Dynamic) errors.push(Std.string(error) + haxe.CallStack.toString(haxe.CallStack.exceptionStack()));
		// Namespace cleanup must also be safe after a failed assertion/exception.
		context.resources.abandon();
		if(extension!=null)extension.abandon();
		sentinels.abandon();
		if (!NativeContextOwnershipOracle.restoreHostContext()) errors.push("Cannot restore host context");
		if (baseline != null) baseline.dispose();
		GraphaxeRuntime.__setCurrentRuntime(previousRuntime);Window.current = previousWindow;
		GPUViewGLState.restore(saved);host.invalidateRenderStateCache();
		return {success:errors.length == 0, assertions:checks, errors:errors, cycles:cycles, reusedNames:reused,
			physicalContextLoss:cycles == 3, scope:extension!=null ? extension.scope : "GX-owned renderer resources; no NanoVG, GXE or native video"};
	}
}

typedef NativeOwnedName = {object:GLObject,id:Int,type:GLObjectType};
typedef NativeOwnershipExtension = {
	var scope:String;
	@:optional function prepareDraw():Void;
	@:optional function afterDraw(pixels:gx.display.BitmapData):Void;
	@:optional function producerNames():Array<{id:Int, type:GLObjectType}>;
	function snapshot():Array<NativeOwnedName>;
	function checkLost():Void;
	function checkRestored():Void;
	function checkInvalidated():Void;
	function checkRendered(pixels:gx.display.BitmapData):Void;
	function checkDisposed():Void;
	function abandon():Void;
};

/** Opt-in fixture only: production native restoration remains gated on external owners. */
@:access(gx._internal.lime.rendering.GLRenderContext)
private class OwnedTestContext extends GLRenderContext {
	public override function abandonContext():Bool {
		abandonNativeResources();
		return true;
	}
}

private class UploadFaultContext extends lime._internal.backend.native.NativeOpenGLRenderContext {
	public var allocated:lime.graphics.opengl.GLTexture;
	public function new() super();
	public override function createTexture():lime.graphics.opengl.GLTexture {
		allocated = super.createTexture();return allocated;
	}
	public override function texImage2D(target:Int, level:Int, internalformat:Int, width:Int, height:Int, border:Int, format:Int, type:Int, data:lime.utils.DataPointer):Void {
		throw "Injected texture upload failure";
	}
}
#end
