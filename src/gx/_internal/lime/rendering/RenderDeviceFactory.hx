package gx._internal.lime.rendering;

import lime.graphics.RenderContextType;
import lime.ui.Window as LimeWindow;
import gx.errors.RenderError;
import gx.rendering.RenderBackend;
import gx.rendering.RenderDevice;

class RenderDeviceFactory
{
	public static function create(?requested:RenderBackend, ?nativeWindow:LimeWindow):RenderDevice
	{
		var resolved = resolveBackend(requested, nativeWindow);

		return switch (resolved)
		{
			case RenderBackend.VULKAN:
				if (nativeWindow == null) throw new RenderError("Graphaxe cannot create a Vulkan render device before the Lime window exists.");
				new VulkanRenderDevice(nativeWindow);
			case RenderBackend.OPENGL, RenderBackend.AUTO:
				new GLRenderDevice(nativeWindow);
		};
	}

	public static function resolveBackend(?requested:RenderBackend, ?nativeWindow:LimeWindow):RenderBackend
	{
		var resolved = RenderBackend.normalize(requested);
		if (resolved != RenderBackend.AUTO)
		{
			return resolved;
		}

		if (nativeWindow != null && nativeWindow.context != null)
		{
			return switch (nativeWindow.context.type)
			{
				case RenderContextType.VULKAN: RenderBackend.VULKAN;
				default: RenderBackend.OPENGL;
			};
		}

		return RenderBackend.OPENGL;
	}
}
