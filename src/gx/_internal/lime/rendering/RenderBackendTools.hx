package gx._internal.lime.rendering;

import lime.graphics.RenderContextType;
import gx.rendering.RenderBackend;

class RenderBackendTools
{
	public static inline function toContextType(value:RenderBackend):RenderContextType
	{
		return switch (RenderBackend.normalize(value))
		{
			case RenderBackend.VULKAN: RenderContextType.VULKAN;
			case RenderBackend.OPENGL: RenderContextType.OPENGL;
			case RenderBackend.AUTO: null;
		};
	}
}
