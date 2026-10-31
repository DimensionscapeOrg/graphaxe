package gx._internal.lime.rendering;

import lime.graphics.opengl.GL;
import lime.graphics.opengl.GLBuffer;
import lime.graphics.opengl.GLFramebuffer;
import lime.graphics.opengl.GLProgram;
import lime.graphics.opengl.GLRenderbuffer;
import lime.graphics.opengl.GLTexture;
import lime.graphics.opengl.GLVertexArrayObject;

/** Typed binding queries. Native getParameter only wraps some legacy object enums. */
class GLBindings
{
	public static inline function buffer(name:Int):GLBuffer {
		#if (js && html5)
		return cast GL.getParameter(name);
		#else
		return GL.getInteger(name);
		#end
	}
	public static inline function framebuffer(name:Int):GLFramebuffer {
		#if (js && html5)
		return cast GL.getParameter(name);
		#else
		return GL.getInteger(name);
		#end
	}
	public static inline function texture(name:Int):GLTexture {
		#if (js && html5)
		return cast GL.getParameter(name);
		#else
		return GL.getInteger(name);
		#end
	}
	public static inline function program():GLProgram {
		#if (js && html5)
		return cast GL.getParameter(GL.CURRENT_PROGRAM);
		#else
		return GL.getInteger(GL.CURRENT_PROGRAM);
		#end
	}
	public static inline function renderbuffer():GLRenderbuffer {
		#if (js && html5)
		return cast GL.getParameter(GL.RENDERBUFFER_BINDING);
		#else
		return GL.getInteger(GL.RENDERBUFFER_BINDING);
		#end
	}
	public static inline function vertexArray():GLVertexArrayObject {
		#if (js && html5)
		return cast GL.getParameter(GL.VERTEX_ARRAY_BINDING);
		#else
		return GL.getInteger(GL.VERTEX_ARRAY_BINDING);
		#end
	}
}
