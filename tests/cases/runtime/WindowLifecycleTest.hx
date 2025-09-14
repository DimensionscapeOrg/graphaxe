package cases.runtime;

import gx.display.Sprite;
import gx.display.Stage;
import gx.events.Event;
import gx.runtime.GraphaxeRuntime;
import gx.runtime.Window;
import utest.Assert;
import utest.Test;

/**
 * Regression coverage for host-window availability during boot-time
 * `Event.ADDED_TO_STAGE` and for min/max window sizes assigned before the
 * native window exists.
 *
 * Before the fix, managed hosts attached the runtime root to the stage from
 * inside the `GraphaxeRuntime` constructor, before the `gx.runtime.Window`
 * back-reference was wired, so `stage.window` resolved to null (or, for
 * secondary windows, to the previous current window) inside application
 * `ADDED_TO_STAGE` handlers. `stage.window.minWidth = ...` there dereferenced
 * null and killed the process on windows/hxcpp release builds. Min/max sizes
 * assigned while a managed window had no native window yet were also silently
 * dropped instead of being stored and applied at native creation.
 */
@:access(gx.runtime.GraphaxeRuntime)
@:access(gx.runtime.Window)
class WindowLifecycleTest extends Test
{
	// Managed-window wrapper in its pre-native state, as during deferred creation.
	static function createDetachedWindow():Window
	{
		var window = Type.createEmptyInstance(Window);
		window.pendingMinSizeRequested = false;
		window.pendingMaxSizeRequested = false;
		return window;
	}

	public function testMinMaxSizeAssignedBeforeNativeWindowIsRetained():Void
	{
		var window = createDetachedWindow();

		window.minWidth = 960;
		window.minHeight = 600;
		Assert.equals(960, window.minWidth);
		Assert.equals(600, window.minHeight);

		window.maxWidth = 1920;
		window.maxHeight = 1080;
		Assert.equals(1920, window.maxWidth);
		Assert.equals(1080, window.maxHeight);

		window.setMinSize(800, 500);
		Assert.equals(800, window.minWidth);
		Assert.equals(500, window.minHeight);

		// The stored request must survive so native window creation can apply it.
		Assert.isTrue(window.pendingMinSizeRequested);
		Assert.isTrue(window.pendingMaxSizeRequested);
	}

	public function testStageWindowIsWiredDuringDeferredRootAttach():Void
	{
		var runtime = Type.createEmptyInstance(GraphaxeRuntime);
		runtime.disposed = false;
		runtime.faulted = false;
		runtime.rootAttachDeferred = true;
		runtime.stage = new Stage(320, 240);
		runtime.stage.graphaxeRuntime = runtime;

		var hostWindow = createDetachedWindow();
		runtime.__setWindow(hostWindow);

		var root = new Sprite();
		runtime.root = root;

		var observedWindow:Window = null;
		var minWidthInsideHandler = -1;
		root.addEventListener(Event.ADDED_TO_STAGE, function(_:Event):Void
		{
			// The exact shape of the crash: window policy applied from the
			// root's ADDED_TO_STAGE handler.
			observedWindow = root.stage.window;
			root.stage.window.minWidth = 960;
			root.stage.window.minHeight = 600;
			minWidthInsideHandler = root.stage.window.minWidth;
		});

		runtime.__attachDeferredRoot();

		Assert.isTrue(root.parent == runtime.stage);
		Assert.isTrue(observedWindow == hostWindow);
		Assert.equals(960, minWidthInsideHandler);
		Assert.equals(600, hostWindow.minHeight);

		// The deferred attach is one-shot.
		Assert.isFalse(runtime.rootAttachDeferred);
		var childrenAfterAttach = runtime.stage.numChildren;
		runtime.__attachDeferredRoot();
		Assert.equals(childrenAfterAttach, runtime.stage.numChildren);
	}
}
