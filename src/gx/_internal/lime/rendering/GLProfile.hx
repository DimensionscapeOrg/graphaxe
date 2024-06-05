package gx._internal.lime.rendering;

/**
 * Internal raw GL/WebGL API family classification for the Lime renderer.
 *
 * This is intentionally not part of Graphaxe's public renderer contract. It exists so the GL
 * backend can choose shader flavors and feature probes based on the active API family.
 */
enum abstract GLProfile(String) from String to String
{
	var UNKNOWN = "unknown";
	var WEBGL1 = "webgl1";
	var WEBGL2 = "webgl2";
	var OPENGLES2 = "opengles2";
	var OPENGLES3 = "opengles3";
	var OPENGL3 = "opengl3";
	var OPENGL_LEGACY_EXT = "opengl_legacy_ext";

	public inline function getLabel():String
	{
		return switch (this)
		{
			case WEBGL1: "WebGL 1";
			case WEBGL2: "WebGL 2";
			case OPENGLES2: "OpenGL ES 2";
			case OPENGLES3: "OpenGL ES 3";
			case OPENGL3: "OpenGL 3+";
			case OPENGL_LEGACY_EXT: "OpenGL Legacy + Extensions";
			default: "Unknown";
		}
	}

	public inline function supportsTextureArrays():Bool
	{
		return this == WEBGL2 || this == OPENGLES3 || this == OPENGL3 || this == OPENGL_LEGACY_EXT;
	}

	public inline function supportsCoreTextureArrays():Bool
	{
		return this == WEBGL2 || this == OPENGLES3 || this == OPENGL3;
	}
}
