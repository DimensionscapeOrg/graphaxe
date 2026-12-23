package cases.runtime;

import gx.display.Sprite;
import gx.math.Rectangle;
import gx.runtime.FullScreenMode;
import gx.runtime.Window;
import lime.app.Application;
import lime.ui.TextInputType;
import lime.ui.WindowAttributes;
import utest.Assert;
import utest.Test;

/**
 * A window that is opened from an event gets its native window only after it. What is set on it until then, right after `new`
 * as a rule, is set on the native window once that is there, in the order it was asked for.
 */
@:access(gx.runtime.Window)
@:access(lime.ui.Window)
class WindowBeforeItsHostTest extends Test
{
	public function testSettingsReachTheNativeWindow():Void
	{
		each(window -> window.title = "Tools", "setTitle Tools");
		each(window -> window.move(20, 30), "move 20 30");
		each(window -> window.x = 40, "move 40 7");
		each(window -> window.y = 50, "move 6 50");
		each(window -> window.resize(320, 200), "resize 320 200");
		each(window -> window.width = 330, "resize 330 480");
		each(window -> window.height = 210, "resize 640 210");
		each(window -> window.borderless = true, "setBorderless true");
		each(window -> window.resizable = true, "setResizable true");
		each(window -> window.maximized = true, "setMinimized false,setMaximized true");
		each(window -> window.minimized = true, "setMaximized false,setMinimized true");
		each(window -> window.opacity = 0.5, "setOpacity 0.5");
		each(window -> window.mouseLock = true, "setMouseLock true");
		each(window -> window.setTextInputType(TextInputType.EMAIL), "setTextInputType " + TextInputType.EMAIL);
		each(window -> window.visible = false, "setVisible false");
	}

	public function testTheyAreMadeInTheirOrder():Void
	{
		each(function(window)
		{
			window.title = "One";
			window.width = 330;
			window.height = 210;
			window.title = "Two";
		}, "setTitle One,resize 330 480,resize 330 210,setTitle Two");
	}

	/** Told by the attributes, so that it isn't seen for a moment. */
	public function testAHiddenOneIsMadeHidden():Void
	{
		var window = open();
		window.visible = false;
		Assert.isTrue(window.pendingNativeWindowAttributes.hidden);
		window.visible = true;
		Assert.isFalse(window.pendingNativeWindowAttributes.hidden);
		finish(window);
	}

	public function testFullscreen():Void
	{
		each(window -> window.fullscreen = true, "setDisplayMode null,setFullscreen true");
		each(function(window)
		{
			window.fullscreen = true;
			window.setFullscreenMode(FullScreenMode.WINDOWED);
		}, "setDisplayMode null,setFullscreen true,setFullscreen false");
	}

	public function testTextInput():Void
	{
		var window = open(), rect = new Rectangle(1, 2, 3, 4), typed:Array<String> = [];
		window.addTextInputListeners((_, _, _) -> {}, typed.push, (_, _) -> {});
		window.setTextInputRect(rect);
		// It may be one that is used for something else next
		rect.setTo(9, 9, 9, 9);
		var host = finish(window);
		Assert.same(["setTextInputEnabled false", "setTextInputEnabled true", "setTextInputRect 1 2 3 4"], host.log);
		host.window.onTextInput.dispatch("a");
		Assert.same(["a"], typed);
	}

	public function testClosedBeforeItIsThere():Void
	{
		var window = open();
		window.title = "Tools";
		window.close();
		window.title = "Late";
		Assert.isTrue(window.disposed);
		Window.flushDeferredHostActions();
		Assert.equals(0, window.host.log.length);
	}

	function each(set:LateWindow->Void, expected:String, ?at:haxe.PosInfos):Void
	{
		var window = open();
		set(window);
		Assert.equals(expected, finish(window).log.join(","), at);
	}

	static function open():LateWindow
	{
		var depth = Window.managedHostCallbackDepth;
		Window.managedHostCallbackDepth = 1;
		var window = new LateWindow();
		Window.managedHostCallbackDepth = depth;
		return window;
	}

	/** The event is over. */
	static function finish(window:LateWindow):HostProbe
	{
		var host = window.host;
		window.__completePendingNativeWindowCreation();
		Assert.isTrue(window.nativeWindow == host.window);
		window.dispose();
		return host;
	}
}

@:access(lime.ui.Window)
private class LateWindow extends Window
{
	public var host:HostProbe;

	public function new()
	{
		var app:LateApplication = Type.createEmptyInstance(LateApplication);
		host = new HostProbe();
		app.host = host.window;
		super(new Sprite(), {}, null, null, app);
	}

	// Neither a page to fill nor input to listen to
	override function __adoptHtml5ManagedScalePolicy():Void {}
	override function __attachManagedListeners():Void {}
	override function __detachManagedListeners():Void {}
}

private class LateApplication extends Application
{
	public var host:lime.ui.Window;

	override public function createWindow(attributes:WindowAttributes):lime.ui.Window return host;
}

/** A native window that notes what is asked of it. */
@:access(lime.ui.Window)
private class HostProbe
{
	public final window:lime.ui.Window = Type.createEmptyInstance(lime.ui.Window);
	public final log:Array<String> = [];

	public function new()
	{
		window.id = -77;
		window.__x = 6;
		window.__y = 7;
		window.__width = 640;
		window.__height = 480;
		window.__minWidth = window.__minHeight = 0;
		window.__maxWidth = window.__maxHeight = 0x7FFFFFFF;
		window.__fullscreen = false;
		window.onTextEdit = new lime.app.Event<String->Int->Int->Void>();
		window.onTextInput = new lime.app.Event<String->Void>();
		window.onKeyDown = new lime.app.Event<lime.ui.KeyCode->lime.ui.KeyModifier->Void>();
		var backend:Dynamic = {
			close: () -> {},
			getDisplay: () -> null,
			getDisplayMode: () -> null,
			getMouseLock: () -> false,
			getOpacity: () -> 1.0,
			move: (x, y) -> log.push('move $x $y'),
			resize: (width, height) -> log.push('resize $width $height'),
			setTextInputRect: function(rect:lime.math.Rectangle)
			{
				log.push('setTextInputRect ${rect.x} ${rect.y} ${rect.width} ${rect.height}');
				return rect;
			}
		};
		for (name in ["setTitle", "setVisible", "setBorderless", "setResizable", "setMaximized", "setMinimized", "setOpacity", "setMouseLock",
			"setFullscreen", "setDisplayMode", "setTextInputEnabled", "setTextInputType"])
			Reflect.setField(backend, name, function(value:Dynamic):Dynamic
			{
				log.push('$name $value');
				return value;
			});
		window.__backend = cast backend;
	}
}
