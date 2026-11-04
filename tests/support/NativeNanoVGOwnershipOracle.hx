package support;

#if (cpp && windows && graphaxe_video_playback_tests && lime_cffi && !macro)
import gx.GraphaxeConfig;
import gx._internal.lime.rendering.GLRenderContext;
import gx._internal.nanovg._internal.NanoVGHandle;
import gx._internal.nanovg._internal.NanoVGNative;
import gx.display.Canvas;
import gx.display.Quad;
import gx.display.Sprite;
import gx.display._internal.GPUViewGLState;
import gx.display._internal.NanoVGCanvasRenderer;
import gx.rendering.GLResourceOwner;
import gx.runtime.GraphaxeRuntime;
import gx.runtime.Window;
import gx.textures.RenderTexture;
import lime._internal.backend.native.NativeCFFI;
import lime.graphics.opengl.GL;
import lime.graphics.opengl.GL.GLObject;
import lime.graphics.opengl.GL.GLObjectType;

/** Actual NanoVG namespace loss, reused raw names and an unrelated live owner. */
@:access(gx.display._internal.NanoVGCanvasRenderer)
@:access(gx.runtime.GraphaxeRuntime)
@:access(gx.runtime.Window)
@:access(gx.rendering.GLResourceOwner)
@:access(gx._internal.lime.rendering.GLRenderContext)
@:access(lime.graphics.opengl.GLObject)
@:access(lime._internal.backend.native.NativeCFFI)
@:headerCode('#include "NanoVGBridge.h"')
@:cppFileCode('#include <windows.h>\n#include <GL/gl.h>')
class NativeNanoVGOwnershipOracle {
	public static function run(host:GLRenderContext):Dynamic {
		var checks = 0, cycles = 0, reused = 0, errors:Array<String> = [];
		function check(ok:Bool, label:String):Void { checks++; if (!ok) errors.push(label); }
		var previousRuntime = GraphaxeRuntime.current, previousWindow = Window.current;
		var saved = GPUViewGLState.capture(true);
		GL.clear(0);
		var renderer = new NanoVGCanvasRenderer();
		var hostHadResources = NanoVGCanvasRenderer.sharedResourcesByContext != null
			&& NanoVGCanvasRenderer.sharedResourcesByContext.exists(host);
		var hostResources = renderer.ensureResources(host);
		var hostNames = names(hostResources.handle).filter(function(entry) return NativeContextOwnershipOracle.live(entry.type, entry.id));
		if (!NativeContextOwnershipOracle.beginContext()) throw "Cannot create NanoVG test context";
		Window.current = null;
		var context = new NanoVGTestContext(), root = new Sprite();
		var runtime:GraphaxeRuntime = null, target:RenderTexture = null;
		var baseline:gx.display.BitmapData = null, delayed:NanoVGHandle = null;
		var sentinels = new GLResourceOwner();
		var types:Array<GLObjectType> = [BUFFER, TEXTURE, FRAMEBUFFER, RENDERBUFFER, PROGRAM, SHADER, VERTEX_ARRAY_OBJECT];
		try {
			for (type in types) for (_ in 0...128) NativeContextOwnershipOracle.createRaw(type);
			runtime = new GraphaxeRuntime(new GraphaxeConfig(96, 64), function() return root, context);
			root.addChild(new Quad(16, 16, 0xAA3355));
			var canvas = new Canvas(); canvas.x = 24;
			canvas.graphics.beginFill(0x55AA33).drawRect(0, 0, 48, 40).endFill();
			canvas.graphics.beginFill(0x3355CC).drawCircle(24, 20, 10).endFill();
			root.addChild(canvas); canvas.sync();
			target = new RenderTexture(runtime, 96, 64, true, false, 1);
			function draw():gx.display.BitmapData {
				runtime.renderToTexture(target, root, null, 1, true, 0x112233, 1);
				return context.captureRenderTarget(target.renderTarget);
			}
			function checkPixels():Void {
				var pixels = draw(), differences = 0;
				for (y in 0...64) for (x in 0...96)
					if (pixels.getPixel32(x, y) != baseline.getPixel32(x, y)) differences++;
				pixels.dispose(); check(differences == 0, "Unchanged Canvas replays with exact pixels after generation changes");
			}
			baseline = draw();
			check(baseline.getPixel32(32, 8) == 0xFF55AA33 && baseline.getPixel32(48, 20) == 0xFF3355CC,
				"Real NanoVG rectangle/circle pixels rendered");
			for (_ in 0...3) {
				var shared = NanoVGCanvasRenderer.sharedResourcesByContext.get(context);
				// Include a native-owned RGBA image as well as NanoVG's default font image.
				var bytes = haxe.io.Bytes.alloc(16); bytes.fill(0, 16, 255);
				check(NanoVGNative.createImageRGBA(shared.handle, 2, 2, 0, bytes.getData()) > 0, "Native-owned image allocated");
				delayed = NanoVGNative.createGL3(NanoVGNative.ANTIALIAS);
				var old = names(shared.handle).concat(names(delayed));
				check(old.length >= 12, "Shader, buffer, VAO, owned image and font storage captured without wrappers");
				var generation = context.getTextureGeneration();
				check(NativeContextOwnershipOracle.destroyContext(), "Original NanoVG context physically destroyed");
				check(untyped __cpp__('wglGetCurrentContext() == 0'), "No current context during runtime abandonment");
				runtime.suspendContext(); runtime.suspendContext();
				check(!NanoVGCanvasRenderer.sharedResourcesByContext.exists(context)
					&& shared.handle == null && shared.drawContext == null, "Lost owner is removed and aliases cleared once");
				check(NanoVGCanvasRenderer.sharedResourcesByContext.get(host) == hostResources,
					"Loss does not remove the unrelated live host's NanoVG owner");
				check(NativeContextOwnershipOracle.createContext(), "Replacement NanoVG namespace created"); cycles++;
				for (type in types) {
					if (type == SHADER) continue; // Programs and shaders share one GL namespace.
					var limit = 128;
					for (entry in old) if ((entry.type == type || (type == PROGRAM && entry.type == SHADER)) && entry.id > limit) limit = entry.id;
					var id = 0;
					for (_ in 0...8192) {
						var allocationType = type, expectedId = id + 1;
						if (type == PROGRAM) for (entry in old)
							if (entry.id == expectedId && entry.type == SHADER) allocationType = SHADER;
						id = NativeContextOwnershipOracle.createRaw(allocationType);
						if (type == PROGRAM && id != expectedId) throw "Driver did not reuse the shared program/shader namespace sequentially";
						if (id == 0 || id > limit) break;
						// glGen only reserves a name. Instantiate raw storage even when
						// the process-global registry belongs to the surviving host.
						switch (type) {
							case BUFFER: NativeCFFI.lime_gl_bind_buffer(GL.ARRAY_BUFFER, id);
							case TEXTURE: NativeCFFI.lime_gl_bind_texture(GL.TEXTURE_2D, id);
							case FRAMEBUFFER: NativeCFFI.lime_gl_bind_framebuffer(GL.FRAMEBUFFER, id);
							case RENDERBUFFER: NativeCFFI.lime_gl_bind_renderbuffer(GL.RENDERBUFFER, id);
							case VERTEX_ARRAY_OBJECT: NativeCFFI.lime_gl_bind_vertex_array(id);
							default:
						}
						if (NativeContextOwnershipOracle.registered(id, allocationType) != null) continue;
						var object = GLObject.fromInt(allocationType, id); sentinels.native.add(allocationType, object);
						switch (type) {
							case BUFFER: GL.bindBuffer(GL.ARRAY_BUFFER, object);
							case TEXTURE: GL.bindTexture(GL.TEXTURE_2D, object);
							case FRAMEBUFFER: GL.bindFramebuffer(GL.FRAMEBUFFER, object);
							case RENDERBUFFER: GL.bindRenderbuffer(GL.RENDERBUFFER, object);
							case VERTEX_ARRAY_OBJECT: GL.bindVertexArray(object);
							default:
						}
						for (entry in old) if (entry.type == allocationType && entry.id == id) reused++;
					}
					if (id == 0 || id <= limit) throw "Could not reserve replacement names";
				}
				// Explicitly exercise CPU destruction with reused names already live.
				// The opt-in unsafe variant demonstrates why ordinary delete is wrong.
				if (Sys.getEnv("GRAPHAXE_NANOVG_UNSAFE_BASELINE") == "1") NanoVGNative.delete(delayed);
				else NanoVGNative.abandon(delayed);
				delayed = null;
				NanoVGCanvasRenderer.abandonSharedResources(context);
				GL.bindVertexArray(null); GL.bindBuffer(GL.ARRAY_BUFFER, null);
				GL.bindTexture(GL.TEXTURE_2D, null); GL.bindFramebuffer(GL.FRAMEBUFFER, null);
				GL.bindRenderbuffer(GL.RENDERBUFFER, null);
				runtime.restoreContext(); checkPixels();
				check(context.getTextureGeneration() == generation + 1, "Exactly one generation advance per loss");
				cpp.vm.Gc.run(true); cpp.vm.Gc.run(true); GL.clear(0);
				for (entry in old) check(NativeContextOwnershipOracle.live(entry.type, entry.id), 'Reused NanoVG name survives abandonment/restoration/GC (${entry.type}, ${entry.id})');
				for (object in sentinels.native.snapshot()) check(NativeContextOwnershipOracle.registered(object.id, sentinels.native.typeOf(object)) == object,
					"Replacement registration identity survives");
				check(GL.getError() == GL.NO_ERROR, "Restored NanoVG/GX GL state is clean");
				sentinels.dispose();
			}
			var shared = NanoVGCanvasRenderer.sharedResourcesByContext.get(context), beforeReset = names(shared.handle);
			var borrowed = sentinels.createTexture(); GL.bindTexture(GL.TEXTURE_2D, borrowed);
			check(NanoVGNative.createImageFromHandle(shared.handle, borrowed.id, 2, 2, NanoVGNative.IMAGE_NODELETE) > 0,
				"Borrowed image recorded without transferring texture ownership");
			runtime.invalidateContext();
			for (entry in beforeReset) check(!NativeContextOwnershipOracle.live(entry.type, entry.id), "Live invalidation deletes owned NanoVG storage");
			check(GL.isTexture(borrowed), "Live invalidation preserves borrowed textures");
			check(!NanoVGCanvasRenderer.sharedResourcesByContext.exists(context), "Live invalidation removes exactly its owner");
			checkPixels();
			var beforeDispose = names(NanoVGCanvasRenderer.sharedResourcesByContext.get(context).handle);
			root.removeChild(canvas, true);
			check(NanoVGCanvasRenderer.sharedResourcesByContext.exists(context), "Canvas disposal does not delete other canvases' device cache");
			runtime.dispose(); context.dispose();
			for (entry in beforeDispose) check(!NativeContextOwnershipOracle.live(entry.type, entry.id), "Device disposal deletes the shared NanoVG cache");
			check(!NanoVGCanvasRenderer.sharedResourcesByContext.exists(context), "Disposed device is no longer retained by NanoVG");
			sentinels.dispose();
		} catch (error:Dynamic) errors.push(Std.string(error) + haxe.CallStack.toString(haxe.CallStack.exceptionStack()));
		if (delayed != null) NanoVGNative.abandon(delayed);
		NanoVGCanvasRenderer.abandonSharedResources(context);
		context.resources.abandon(); sentinels.abandon();
		if (!NativeContextOwnershipOracle.restoreHostContext()) errors.push("Cannot restore host context");
		for (entry in hostNames) check(NativeContextOwnershipOracle.live(entry.type, entry.id), "Surviving host's NanoVG storage remains live");
		if (!hostHadResources) NanoVGCanvasRenderer.invalidateSharedResources(host);
		renderer.dispose();
		if (baseline != null) baseline.dispose();
		GraphaxeRuntime.__setCurrentRuntime(previousRuntime); Window.current = previousWindow;
		GPUViewGLState.restore(saved); host.invalidateRenderStateCache();
		return {success:errors.length == 0, assertions:checks, errors:errors, cycles:cycles, reusedNames:reused,
			physicalContextLoss:cycles == 3, scope:"NanoVG and Canvas ownership/replay; no native video or driver reset"};
	}

	static function names(handle:NanoVGHandle):Array<{type:GLObjectType, id:Int}> {
		var raw:Array<Int> = untyped __cpp__('hx_nvg_test_resource_names({0})', handle);
		var result:Array<{type:GLObjectType, id:Int}> = [];
		for (i in 0...Std.int(raw.length / 2)) {
			var type:GLObjectType = switch (raw[i * 2]) {
				case 0x82E2: PROGRAM;
				case 0x82E1: SHADER;
				case 0x8892: BUFFER;
				case 0x85B5: VERTEX_ARRAY_OBJECT;
				case 0x0DE1: TEXTURE;
				default: throw "Unknown raw NanoVG resource type";
			};
			result.push({type:type, id:raw[i * 2 + 1]});
		}
		return result;
	}
}

@:access(gx._internal.lime.rendering.GLRenderContext)
private class NanoVGTestContext extends GLRenderContext {
	public override function abandonContext():Bool {
		abandonNativeResources();
		return true;
	}
}
#end
