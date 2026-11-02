package support;

#if (cpp && windows && graphaxe_video_playback_tests && lime_cffi && !macro)
import gx._internal.lime.rendering.GLBindings;
import gx._internal.lime.rendering.GLRenderContext;
import gx._internal.lime.rendering.NativeGLResources;
import gx.display._internal.GPUViewGLState;
import lime._internal.backend.native.NativeCFFI;
import lime.graphics.opengl.GL;
import lime.graphics.opengl.GL.GLObject;
import lime.graphics.opengl.GL.GLObjectType;

/** Real, unshared WGL namespace replacement; the application's context survives. */
@:access(lime.graphics.opengl.GLObject)
@:access(lime._internal.backend.native.NativeCFFI)
@:buildXml('<target id="haxe"><lib name="opengl32.lib" /></target>')
@:cppFileCode('
#include <windows.h>
#include <GL/gl.h>
namespace gx_context_ownership_test {
struct Contexts {
    HDC hostDC;
    HGLRC host, active;
    Contexts() : hostDC(0), host(0), active(0) {}
    bool begin() {
        hostDC = wglGetCurrentDC(); host = wglGetCurrentContext();
        return hostDC && host && create();
    }
    bool create() {
        if (active) return false;
        // No wglShareLists: destruction really loses this namespace.
        active = wglCreateContext(hostDC);
        return active && wglMakeCurrent(hostDC, active);
    }
    bool destroy() {
        if (!active) return false;
        if (!wglMakeCurrent(0, 0)) return false;
        bool ok = wglDeleteContext(active) != 0;
        if (ok) active = 0;
        return ok;
    }
    bool restore() {
        bool ok = !active || destroy();
        return wglMakeCurrent(hostDC, host) && ok;
    }
};
inline Contexts& contexts() { static Contexts value; return value; }
}
')
class NativeContextOwnershipOracle {
	public static function beginContext():Bool return untyped __cpp__('gx_context_ownership_test::contexts().begin()');
	public static function destroyContext():Bool return untyped __cpp__('gx_context_ownership_test::contexts().destroy()');
	public static function createContext():Bool return untyped __cpp__('gx_context_ownership_test::contexts().create()');
	public static function restoreHostContext():Bool return untyped __cpp__('gx_context_ownership_test::contexts().restore()');
	public static function run(host:GLRenderContext):Dynamic {
		var checks = 0, errors:Array<String> = [], recreated = 0, reused = 0;
		function check(ok:Bool, label:String):Void {checks++;if (!ok) errors.push(label);}
		var saved = GPUViewGLState.capture(true);
		GL.clear(0); // Drain any earlier host retirements in the host's namespace.
		var foreign = GL.createTexture();
		GL.bindTexture(GL.TEXTURE_2D, foreign);
		var foreignId = foreign.id;
		var types:Array<GLObjectType> = [BUFFER, TEXTURE, FRAMEBUFFER, RENDERBUFFER, PROGRAM, SHADER, VERTEX_ARRAY_OBJECT];
		for (cycle in 0...3) {
			var owner = new NativeGLResources(), replacement = new NativeGLResources();
			var old:Array<GLObject> = [], ids:Array<Int> = [], next:Array<GLObject> = [];
			var began:Bool = untyped __cpp__('gx_context_ownership_test::contexts().begin()');
			if (!began) {
				errors.push("Cannot create an isolated native test context");
				check(untyped __cpp__('gx_context_ownership_test::contexts().restore()'), "Host restored after test setup failure");
				break;
			}
			try {
				for (type in types) {
					// Lime's registry is process-global. Do not collide with the host's
					// still-live names while creating the isolated loss fixture.
					var id = 0;
					for (_ in 0...4096) {
						id = createRaw(type);
						if (id == 0) throw "Native GL allocation failed";
						if (registered(id, type) == null) break;
						id = 0;
					}
					if (id == 0) throw "No unused fixture name available";
					var object = GLObject.fromInt(type, id);
					owner.add(type, object);owner.add(type, object);
					old.push(object);ids.push(id);
					bind(type, object);
					check(live(type, id), 'Cycle $cycle: original resource is live ($type)');
				}
				check(owner.count == types.length, "Duplicate ownership does not grow the set");
				var borrowed = @:privateAccess new GLObject(ids[0]), rejected = false;
				try owner.add(BUFFER, borrowed) catch (_:gx.errors.StateError) rejected = true;
				check(rejected && owner.count == types.length, "Borrowed handles cannot become owned");
				check(untyped __cpp__('gx_context_ownership_test::contexts().destroy()'), "Original WGL context destroyed");
				check(untyped __cpp__('wglGetCurrentContext() == 0'), "No GL context during abandonment");
				// Simulate an owner arriving too late, after one name was registered
				// again. Preflight must reject the whole set without partial mutation.
				var shadow = new GLObject(ids[3]);
				shadow.ptr = NativeCFFI.lime_gl_object_register(ids[3], types[3], shadow);
				var lateRejected = false;
				try owner.abandon() catch (_:gx.errors.StateError) lateRejected = true;
				check(lateRejected && owner.count == types.length, "Late abandonment rejects the whole set");
				for (i in 0...types.length) check(old[i].id == ids[i] && old[i].ptr != null, "Rejected abandonment leaves every old alias unchanged");
				check(registered(ids[3], types[3]) == shadow, "Rejected abandonment preserves the replacement registration");
				NativeCFFI.lime_gl_object_deregister(shadow);shadow.ptr = null;shadow.id = 0;
				#if !graphaxe_test_skip_gl_abandonment
				owner.abandon();owner.abandon();
				#end
				check(owner.count == 0, "Loss releases the ownership set, idempotently");
				for (i in 0...types.length) {
					check(old[i].id == 0 && old[i].ptr == null && old[i].refs == null, "Old aliases are inert");
					check(registered(ids[i], types[i]) == null, "Old finalizer registration removed before recreation");
				}
				check(registered(foreignId, TEXTURE) == foreign && foreign.id == foreignId,
					"Loss does not alter the surviving host's registered texture");
				if (!(untyped __cpp__('gx_context_ownership_test::contexts().create()'))) throw "Cannot create replacement WGL context";
				recreated++;
				for (i in 0...types.length) {
					var type = types[i], id = 0;
					for (_ in 0...4096) {id = createRaw(type);if (id == ids[i] || id == 0) break;}
					if (id != ids[i]) throw 'Driver did not reuse the fixture name ($type)';
					reused++;
					#if !graphaxe_test_skip_gl_abandonment
					var object = GLObject.fromInt(type, id);
					replacement.add(type, object);next.push(object);bind(type, object);
					check(object != old[i], "Reused numeric name has a new wrapper identity");
					check(live(type, id), "Replacement resource is live");
					#end
				}
				#if !graphaxe_test_skip_gl_abandonment
				old = null;
				cpp.vm.Gc.run(true);cpp.vm.Gc.run(true);
				GL.bindFramebuffer(GL.FRAMEBUFFER, null);
				GL.clear(GL.COLOR_BUFFER_BIT); // Lime drains its native deletion queue here.
				for (i in 0...types.length) {
					check(live(types[i], ids[i]), "GC of old wrappers cannot delete a reused name");
					check(registered(ids[i], types[i]) == next[i], "Replacement registry identity survives GC");
				}
				// Explicit deletion removes ownership without changing unrelated entries.
				GL.deleteBuffer(cast next[0]);
				check(replacement.remove(next[0]) && !replacement.remove(next[0]) && replacement.count == types.length - 1,
					"Explicit retirement removes exactly one owned entry");
				#end
				check(GL.getError() == GL.NO_ERROR, "Replacement GL state is clean");
			} catch (error:Dynamic) errors.push(Std.string(error) + haxe.CallStack.toString(haxe.CallStack.exceptionStack()));
			// Disarm registrations before destroying the test namespace or restoring
			// the host, including when running the intentionally broken baseline.
			try {owner.abandon();replacement.abandon();} catch (error:Dynamic) errors.push("Cleanup: " + Std.string(error));
			check(untyped __cpp__('gx_context_ownership_test::contexts().restore()'), "Original application context restored");
			check(GL.isTexture(foreign), "Host texture survives actual loss of the separate context");
		}
		GL.deleteTexture(foreign);GPUViewGLState.restore(saved);host.invalidateRenderStateCache();
		return {success:errors.length == 0, assertions:checks, errors:errors, cycles:recreated,
			physicalContextLoss:recreated == 3, reusedNames:reused, scope:"native object ownership, not full renderer recovery"};
	}

	public static function registered(id:Int, type:GLObjectType):GLObject return NativeCFFI.lime_gl_object_from_id(id, type);
	public static function createRaw(type:GLObjectType):Int return switch (type) {
		case BUFFER: NativeCFFI.lime_gl_create_buffer();
		case TEXTURE: NativeCFFI.lime_gl_create_texture();
		case FRAMEBUFFER: NativeCFFI.lime_gl_create_framebuffer();
		case RENDERBUFFER: NativeCFFI.lime_gl_create_renderbuffer();
		case PROGRAM: NativeCFFI.lime_gl_create_program();
		case SHADER: NativeCFFI.lime_gl_create_shader(GL.VERTEX_SHADER);
		case VERTEX_ARRAY_OBJECT: NativeCFFI.lime_gl_create_vertex_array();
		default: throw "Unexpected fixture type";
	}
	static function bind(type:GLObjectType, object:GLObject):Void {
		switch (type) {
			case BUFFER: GL.bindBuffer(GL.ARRAY_BUFFER, object);
			case TEXTURE: GL.bindTexture(GL.TEXTURE_2D, object);
			case FRAMEBUFFER: GL.bindFramebuffer(GL.FRAMEBUFFER, object);
			case RENDERBUFFER: GL.bindRenderbuffer(GL.RENDERBUFFER, object);
			case VERTEX_ARRAY_OBJECT: GL.bindVertexArray(object);
			default:
		}
	}
	public static function live(type:GLObjectType, id:Int):Bool return switch (type) {
		case BUFFER: NativeCFFI.lime_gl_is_buffer(id);
		case TEXTURE: NativeCFFI.lime_gl_is_texture(id);
		case FRAMEBUFFER: NativeCFFI.lime_gl_is_framebuffer(id);
		case RENDERBUFFER: NativeCFFI.lime_gl_is_renderbuffer(id);
		case PROGRAM: NativeCFFI.lime_gl_is_program(id);
		case SHADER: NativeCFFI.lime_gl_is_shader(id);
		case VERTEX_ARRAY_OBJECT: NativeCFFI.lime_gl_is_vertex_array(id);
		default: false;
	}
}
#end
