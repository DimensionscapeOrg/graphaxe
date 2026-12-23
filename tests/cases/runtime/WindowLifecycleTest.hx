package cases.runtime;

import gx.display.Sprite;
import gx.display.Stage;
import gx.GraphaxeConfig;
import gx._internal.lime.GraphaxeApplication;
import gx._internal.lime.rendering.GLRenderContext;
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
@:access(lime.ui.Window)
@:access(gx._internal.lime.GraphaxeApplication)
class WindowLifecycleTest extends Test
{
	public function testCloseRetainsOwnerUntilRuntimeAndDeviceHaveFinished():Void {
		var previousRuntime=GraphaxeRuntime.current,previousWindow=Window.current;
		for(primary in [false,true])for(active in [true,false]) {
			var window=createDetachedWindow(),root=new Sprite(),context=new CloseProbeContext();
			var runtime=new GraphaxeRuntime(new GraphaxeConfig(32,32),function()return root,context);
			window.runtime=runtime;window.root=root;window.managedExternally=primary;
			runtime.__setWindow(window);Window.current=window;
			var order:Array<String>=[];
			runtime.addEventListener(Event.CONTEXT_INVALIDATING,function(_) {
				Assert.equals(runtime,GraphaxeRuntime.current);Assert.equals(window,runtime.window);
				Assert.equals(window,Window.current);order.push("resources");
			});
			root.addEventListener(Event.REMOVED_FROM_STAGE,function(_) {
				Assert.equals(window,Window.current);order.push("root");
			});
			var device=new CloseProbeDevice(context,function() {
				Assert.equals(window,Window.current);Assert.isTrue(runtime.disposed);order.push("device");
			});
			window.device=device;
			if(!active){Window.current=previousWindow;GraphaxeRuntime.__setCurrentRuntime(previousRuntime);}
			if(primary) {
				var app=Type.createEmptyInstance(GraphaxeApplication);
				app.runtime=runtime;app.runtimeWindow=window;app.device=device;app.disposeGraphaxe();app.disposeGraphaxe();
			}else {window.onWindowClose();window.dispose();}
			Assert.same(["resources","root","device"],order);
			Assert.isTrue(window.disposed);Assert.isTrue(runtime.disposed);
			Assert.isFalse(Window.current==window);Assert.isFalse(GraphaxeRuntime.current==runtime);
		}
		Window.current=previousWindow;GraphaxeRuntime.__setCurrentRuntime(previousRuntime);
	}
	public function testNativeCloseDoesNotSkipLimeApplicationCleanup():Void
	{
		var host = Type.createEmptyInstance(lime.ui.Window);
		host.id = -1;
		// No native host or graphics context: exercise Lime's real listener dispatch.
		for (name in ["onActivate", "onClose", "onDeactivate", "onFocusIn", "onFocusOut",
			"onKeyDown", "onKeyUp", "onLeave", "onMouseDown", "onMouseMove", "onMouseUp",
			"onMouseWheel", "onDropFile", "onRender", "onRenderContextLost", "onRenderContextRestored", "onResize"])
			Reflect.setField(host, name, new lime.app.Event<Void->Void>());
		var window = createDetachedWindow();
		window.nativeWindow = host;
		window.nativeCloseDispatching = false;
		host.onClose.add(window.onWindowClose);
		var applicationRemovedHost = false;
		host.onClose.add(function() applicationRemovedHost = true, false, -10000);

		host.onClose.dispatch();

		Assert.isTrue(window.disposed);
		Assert.isTrue(applicationRemovedHost);
		Window.flushDeferredHostActions();
		Assert.isFalse(host.onClose.has(window.onWindowClose));
	}

	/** Its own native window goes with it. The application's isn't its to close, and one that is closing needs no second time. */
	public function testDisposeClosesTheNativeWindow():Void
	{
		for (external in [false, true]) for (inEvent in [false, true])
		{
			var closed = 0, host = Type.createEmptyInstance(lime.ui.Window), backend:Dynamic = {close: () -> closed++};
			host.id = -1;
			host.__backend = cast backend;
			var window = new DetachedWindow();
			window.nativeWindow = host;
			window.managedExternally = external;
			var expected = external ? 0 : 1;
			if (inEvent)
			{
				// Not while the host is still in the middle of telling it something
				Window.runManagedHostCallback(function()
				{
					window.dispose();
					Assert.equals(0, closed);
				});
				Window.flushDeferredHostActions();
			}
			else window.dispose();
			Assert.equals(expected, closed);
			window.dispose();
			Assert.equals(expected, closed);
		}
	}

	public function testOneThatClosesIsNotClosedAgain():Void
	{
		var closed = 0, host = Type.createEmptyInstance(lime.ui.Window), backend:Dynamic = {close: () -> closed++};
		host.id = -1;
		host.__backend = cast backend;
		var window = new DetachedWindow();
		window.nativeWindow = host;
		window.onWindowClose();
		Window.flushDeferredHostActions();
		Assert.isTrue(window.disposed);
		Assert.equals(0, closed);
	}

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

/** One without a page, a loop or input to listen to. */
private class DetachedWindow extends Window
{
	public function new()
	{
		super(null, null, null, null, Type.createEmptyInstance(DetachedApplication));
	}

	override function __completeNativeWindowCreation(attributes:lime.ui.WindowAttributes):Void {}
	override function __detachManagedListeners():Void {}
}

private class DetachedApplication extends lime.app.Application {}

private class CloseProbeContext extends GLRenderContext {
	public function new()super();
	public override function flushCommands():Void {}
}
private class CloseProbeDevice implements gx.rendering.RenderDevice {
	public var context(get,never):gx.rendering.RenderContext;
	var value:gx.rendering.RenderContext;
	var release:Void->Void;
	public function new(value:gx.rendering.RenderContext,release:Void->Void){this.value=value;this.release=release;}
	function get_context():gx.rendering.RenderContext return value;
	public function dispose():Void release();
	public function invalidate():Void {}
	public function setProfilingEnabled(enabled:Bool):Void {}
}
