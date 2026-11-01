package gx._internal.lime.rendering;

import lime.graphics.opengl.GL;
import lime.graphics.opengl.GLBuffer;
import lime.graphics.opengl.GLFramebuffer;
import lime.graphics.opengl.GLProgram;
import lime.graphics.opengl.GLRenderbuffer;
import lime.graphics.opengl.GLTexture;
import lime.graphics.opengl.GLVertexArrayObject;
#if !(js && html5)
import lime.graphics.opengl.GL.GLObject;
import lime.graphics.opengl.GL.GLObjectType;
#if (!macro && lime_cffi && (lime_opengl || lime_opengles))
import lime._internal.backend.native.NativeCFFI;
#end
#end

/** Typed, borrowed binding queries. Observing external GL state must not transfer ownership to Lime. */
class GLBindings
{
	public static inline function buffer(name:Int):GLBuffer {
		#if (js && html5)
		return cast GL.getParameter(name);
		#else
		return borrow(BUFFER, GL.getInteger(name));
		#end
	}
	public static inline function framebuffer(name:Int):GLFramebuffer {
		#if (js && html5)
		return cast GL.getParameter(name);
		#else
		return borrow(FRAMEBUFFER, GL.getInteger(name));
		#end
	}
	public static inline function texture(name:Int):GLTexture {
		#if (js && html5)
		return cast GL.getParameter(name);
		#else
		return borrow(TEXTURE, GL.getInteger(name));
		#end
	}
	public static inline function program():GLProgram {
		#if (js && html5)
		return cast GL.getParameter(GL.CURRENT_PROGRAM);
		#else
		return borrow(PROGRAM, GL.getInteger(GL.CURRENT_PROGRAM));
		#end
	}
	public static inline function renderbuffer():GLRenderbuffer {
		#if (js && html5)
		return cast GL.getParameter(GL.RENDERBUFFER_BINDING);
		#else
		return borrow(RENDERBUFFER, GL.getInteger(GL.RENDERBUFFER_BINDING));
		#end
	}
	public static inline function vertexArray():GLVertexArrayObject {
		#if (js && html5)
		return cast GL.getParameter(GL.VERTEX_ARRAY_BINDING);
		#else
		return borrow(VERTEX_ARRAY_OBJECT, GL.getInteger(GL.VERTEX_ARRAY_BINDING));
		#end
	}
	public static inline function vertexBuffer(location:Int):GLBuffer {
		#if (js && html5)
		return cast GL.getVertexAttrib(location, GL.VERTEX_ATTRIB_ARRAY_BUFFER_BINDING);
		#else
		return borrow(BUFFER, GL.getVertexAttribi(location, GL.VERTEX_ATTRIB_ARRAY_BUFFER_BINDING));
		#end
	}

	#if !(js && html5)
	private static inline function borrow(type:GLObjectType, id:Int):GLObject {
		if (id == 0) return null;
		#if (!macro && lime_cffi && (lime_opengl || lime_opengles))
		// Preserve identity and lifetime for resources that already belong to Lime.
		var registered = @:privateAccess NativeCFFI.lime_gl_object_from_id(id, type);
		if (registered != null) return registered;
		#end
		// GLObject.fromInt registers unknown IDs for GC. A borrowed handle has no ptr/finalizer.
		// Do not cache it: raw owners can delete resources and recycle their numeric IDs.
		return @:privateAccess new GLObject(id);
	}
	#end
}
