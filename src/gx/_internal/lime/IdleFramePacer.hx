package gx._internal.lime;

import lime.ui.Window as LimeWindow;
import gx.runtime.GraphaxeRuntime;

/**
	Lowers the application's frame rate to `GraphaxeRuntime.idleFrameRate` while the main window is idle, and
	restores it on input, a present request or an animation. Raising Lime's frame rate makes the next frame due
	at once, so a window woken by input answers without waiting out an idle frame.
**/
@:access(gx.runtime.GraphaxeRuntime)
class IdleFramePacer
{
	private var runtime:GraphaxeRuntime;
	private var window:LimeWindow;
	/** The frame rate before pacing lowered it; 0 while not lowered. */
	private var fullFrameRate:Float = 0.0;

	public function new(runtime:GraphaxeRuntime, window:LimeWindow)
	{
		this.runtime = runtime;
		this.window = window;
		runtime.wakeListener = wake;
	}

	/** After each frame, drawn or skipped. */
	public function frameDone():Void
	{
		if (!runtime.idleForFramePacing())
		{
			wake();
			return;
		}
		if (fullFrameRate > 0.0 || window.frameRate <= runtime.idleFrameRate) return;
		fullFrameRate = window.frameRate;
		window.frameRate = runtime.idleFrameRate;
	}

	public function wake():Void
	{
		if (fullFrameRate <= 0.0) return;
		// an app that changed the frame rate meanwhile keeps its own
		if (window.frameRate == runtime.idleFrameRate) window.frameRate = fullFrameRate;
		fullFrameRate = 0.0;
	}

	public function dispose():Void
	{
		wake();
		runtime.wakeListener = null;
	}
}
