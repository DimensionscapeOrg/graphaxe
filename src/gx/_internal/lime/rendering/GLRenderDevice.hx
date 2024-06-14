package gx._internal.lime.rendering;

import lime.ui.Window as LimeWindow;
import gx.rendering.RenderContext;
import gx.rendering.RenderDevice;

class GLRenderDevice implements RenderDevice
{
	public var context(get, never):RenderContext;

	private var renderContext:GLRenderContext;

	public function new(?nativeWindow:LimeWindow)
	{
		renderContext = new GLRenderContext(nativeWindow);
	}

	public function invalidate():Void
	{
		renderContext.invalidate();
	}

	public function dispose():Void
	{
		renderContext.dispose();
	}

	public function setProfilingEnabled(value:Bool):Void
	{
		renderContext.setProfilingEnabled(value);
	}

	private function get_context():RenderContext
	{
		return renderContext;
	}
}
