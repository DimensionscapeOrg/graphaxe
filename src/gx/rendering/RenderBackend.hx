package gx.rendering;

/**
 * Preferred renderer backend requested at boot time.
 *
 * `AUTO` preserves the historical behavior: Graphaxe keeps using its existing
 * OpenGL renderer unless a future backend-specific implementation is available.
 */
enum abstract RenderBackend(String) from String to String
{
	var AUTO = "auto";
	var OPENGL = "opengl";
	var VULKAN = "vulkan";

	public static inline function normalize(value:RenderBackend):RenderBackend
	{
		return switch (value)
		{
			case OPENGL: OPENGL;
			case VULKAN: VULKAN;
			default: AUTO;
		};
	}

	public static inline function isValid(value:RenderBackend):Bool
	{
		return value == AUTO || value == OPENGL || value == VULKAN;
	}
}
