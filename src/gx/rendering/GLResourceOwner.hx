package gx.rendering;

import lime.graphics.opengl.GL;
import lime.graphics.opengl.GLBuffer;
import lime.graphics.opengl.GLFramebuffer;
import lime.graphics.opengl.GLProgram;
import lime.graphics.opengl.GLRenderbuffer;
import lime.graphics.opengl.GLShader;
import lime.graphics.opengl.GLTexture;
import lime.graphics.opengl.GLVertexArrayObject;
import gx._internal.lime.rendering.GLBindings;
#if (!macro && lime_cffi && (lime_opengl || lime_opengles) && !(js && html5))
import gx._internal.lime.rendering.NativeGLResources;
import lime.graphics.opengl.GL.GLObject;
import lime.graphics.opengl.GL.GLObjectType;
#end

/** Allocation/retirement boundary for one renderer. No draw-time bookkeeping.
 * Native wrappers stay owned until explicit retirement, invalidation or loss.
 * Borrowed bindings and producer-owned video textures must never be added.
 */
class GLResourceOwner {
	#if (!macro && lime_cffi && (lime_opengl || lime_opengles) && !(js && html5))
	private var native = new NativeGLResources();
	#end
	public function new() {}

	public inline function createBuffer():GLBuffer {
		var value = GL.createBuffer();
		#if (!macro && lime_cffi && (lime_opengl || lime_opengles) && !(js && html5))
		native.add(BUFFER, value);
		#end
		return value;
	}
	public inline function createTexture():GLTexture {
		var value = GL.createTexture();
		#if (!macro && lime_cffi && (lime_opengl || lime_opengles) && !(js && html5))
		native.add(TEXTURE, value);
		#end
		return value;
	}
	public inline function createFramebuffer():GLFramebuffer {
		var value = GL.createFramebuffer();
		#if (!macro && lime_cffi && (lime_opengl || lime_opengles) && !(js && html5))
		native.add(FRAMEBUFFER, value);
		#end
		return value;
	}
	public inline function createRenderbuffer():GLRenderbuffer {
		var value = GL.createRenderbuffer();
		#if (!macro && lime_cffi && (lime_opengl || lime_opengles) && !(js && html5))
		native.add(RENDERBUFFER, value);
		#end
		return value;
	}
	public inline function createProgram():GLProgram {
		var value = GL.createProgram();
		#if (!macro && lime_cffi && (lime_opengl || lime_opengles) && !(js && html5))
		native.add(PROGRAM, value);
		#end
		return value;
	}
	public inline function createShader(type:Int):GLShader {
		var value = GL.createShader(type);
		#if (!macro && lime_cffi && (lime_opengl || lime_opengles) && !(js && html5))
		native.add(SHADER, value);
		#end
		return value;
	}
	public inline function createVertexArray():GLVertexArrayObject {
		var value = GL.createVertexArray();
		#if (!macro && lime_cffi && (lime_opengl || lime_opengles) && !(js && html5))
		native.add(VERTEX_ARRAY_OBJECT, value);
		#end
		return value;
	}

	public inline function deleteBuffer(value:GLBuffer):Void {
		#if (!macro && lime_cffi && (lime_opengl || lime_opengles) && !(js && html5))
		if (!native.contains(value)) return;
		#end
		GL.deleteBuffer(value);
		#if (!macro && lime_cffi && (lime_opengl || lime_opengles) && !(js && html5))
		native.retire(value);
		#end
	}
	public inline function deleteTexture(value:GLTexture):Void {
		#if (!macro && lime_cffi && (lime_opengl || lime_opengles) && !(js && html5))
		if (!native.contains(value)) return;
		#end
		GL.deleteTexture(value);
		#if (!macro && lime_cffi && (lime_opengl || lime_opengles) && !(js && html5))
		native.retire(value);
		#end
	}
	public inline function deleteFramebuffer(value:GLFramebuffer):Void {
		#if (!macro && lime_cffi && (lime_opengl || lime_opengles) && !(js && html5))
		if (!native.contains(value)) return;
		#end
		GL.deleteFramebuffer(value);
		#if (!macro && lime_cffi && (lime_opengl || lime_opengles) && !(js && html5))
		native.retire(value);
		#end
	}
	public inline function deleteRenderbuffer(value:GLRenderbuffer):Void {
		#if (!macro && lime_cffi && (lime_opengl || lime_opengles) && !(js && html5))
		if (!native.contains(value)) return;
		#end
		GL.deleteRenderbuffer(value);
		#if (!macro && lime_cffi && (lime_opengl || lime_opengles) && !(js && html5))
		native.retire(value);
		#end
	}
	public inline function deleteProgram(value:GLProgram):Void {
		#if (!macro && lime_cffi && (lime_opengl || lime_opengles) && !(js && html5))
		if (!native.contains(value)) return;
		#end
		GL.deleteProgram(value);
		#if (!macro && lime_cffi && (lime_opengl || lime_opengles) && !(js && html5))
		native.retire(value);
		#end
	}
	public inline function deleteShader(value:GLShader):Void {
		#if (!macro && lime_cffi && (lime_opengl || lime_opengles) && !(js && html5))
		if (!native.contains(value)) return;
		#end
		GL.deleteShader(value);
		#if (!macro && lime_cffi && (lime_opengl || lime_opengles) && !(js && html5))
		native.retire(value);
		#end
	}
	public inline function deleteVertexArray(value:GLVertexArrayObject):Void {
		#if (!macro && lime_cffi && (lime_opengl || lime_opengles) && !(js && html5))
		if (!native.contains(value)) return;
		#end
		GL.deleteVertexArray(value);
		#if (!macro && lime_cffi && (lime_opengl || lime_opengles) && !(js && html5))
		native.retire(value);
		#end
	}

	#if (!macro && lime_cffi && (lime_opengl || lime_opengles) && !(js && html5))
	/** Remaining native names, including mesh/video aliases held outside the cache. */
	public function dispose():Void {
		// Deleting a current program only marks it for deletion. Do not let
		// another renderer snapshot a pending-deleted, unregistered program.
		var bound:GLObject=GLBindings.program();
		if(native.contains(bound) && native.typeOf(bound)==PROGRAM)GL.useProgram(null);
		for (object in native.snapshot()) switch (native.typeOf(object)) {
			case BUFFER: deleteBuffer(object);
			case TEXTURE: deleteTexture(object);
			case FRAMEBUFFER: deleteFramebuffer(object);
			case RENDERBUFFER: deleteRenderbuffer(object);
			case PROGRAM: deleteProgram(object);
			case SHADER: deleteShader(object);
			case VERTEX_ARRAY_OBJECT: deleteVertexArray(object);
			default: throw new gx.errors.StateError("Unsupported owned GL resource type.");
		}
	}
	public function abandon():Void native.abandon();
	public function buffers():Array<GLBuffer> return [for (object in native.snapshot()) if (native.typeOf(object) == BUFFER) object];
	#end
}
