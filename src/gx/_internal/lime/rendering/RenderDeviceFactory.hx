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

	/**
		Why the window's context can't back the backend asked for, or null when it can. Only an OpenGL device on a real
		window is checked: a window whose driver made no GL context (Lime then falls back to a software SDL renderer,
		or to nothing) has no context of type OPENGL, OPENGLES or WEBGL. Without a window (headless) nothing is checked.
	**/
	public static function unusableContext(?requested:RenderBackend, ?nativeWindow:LimeWindow):Null<String>
	{
		if (nativeWindow == null || resolveBackend(requested, nativeWindow) == RenderBackend.VULKAN) return null;
		var context = nativeWindow.context;
		if (context == null) return "The window has no graphics context: the graphics driver couldn't make an OpenGL context.";
		return switch (context.type)
		{
			case RenderContextType.OPENGL, RenderContextType.OPENGLES, RenderContextType.WEBGL: null;
			default: 'The window\'s graphics context is ${context.type}, not OpenGL: the graphics driver couldn\'t make an OpenGL context.';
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
