package cases.runtime;

import utest.Assert;
import utest.Test;
#if openfl
import gx.compat.openfl.GraphaxeView;
import gx.display.Sprite;
import gx.events.Event;
#end

/**
 * A view in an OpenFL application is told by its window when the graphics context is lost, and when there is one again. Runs
 * with OpenFL only: `haxe test-runtime.hxml -lib openfl -D UTEST_PATTERN=OpenFLViewContextTest`.
 */
#if openfl
@:access(gx.compat.openfl.GraphaxeView)
@:access(gx.runtime.GraphaxeRuntime)
@:access(openfl.display.DisplayObject)
@:access(lime.ui.Window)
@:access(lime.graphics.opengl.GL)
#end
class OpenFLViewContextTest extends Test
{
	#if openfl
	var previous:Dynamic;

	function setup():Void
	{
		previous = lime.graphics.opengl.GL.context;
		lime.graphics.opengl.GL.context = cast js.Browser.document.createCanvasElement().getContext("webgl2");
	}

	function teardown():Void lime.graphics.opengl.GL.context = previous;

	public function testTheRuntimeIsTold():Void
	{
		var view = new GraphaxeView(() -> new Sprite(), new gx.GraphaxeConfig(32, 32)), window = fakeWindow();
		var lost = 0;
		view.runtime.addEventListener(Event.CONTEXT_LOST, _ -> lost++);
		show(view, window);
		window.onRenderContextLost.dispatch();
		Assert.equals(1, lost);
		Assert.isTrue(view.runtime.contextLost);
		window.onRenderContextRestored.dispatch(null);
		Assert.isFalse(view.runtime.contextLost);
		view.dispose();
		Assert.equals(0, listeners(window));
	}

	/** Its textures are gone all the same when it isn't on the stage just then. */
	public function testAViewThatIsNotOnTheStage():Void
	{
		var view = new GraphaxeView(() -> new Sprite(), new gx.GraphaxeConfig(32, 32)), window = fakeWindow(), other = fakeWindow();
		show(view, window);
		view.dispatchEvent(new openfl.events.Event(openfl.events.Event.REMOVED_FROM_STAGE));
		window.onRenderContextLost.dispatch();
		Assert.isTrue(view.runtime.contextLost);
		window.onRenderContextRestored.dispatch(null);
		Assert.isFalse(view.runtime.contextLost);
		show(view, window);
		Assert.equals(2, listeners(window), "listened to twice");
		// It may come back in another window
		show(view, other);
		Assert.equals(0, listeners(window));
		Assert.equals(2, listeners(other));
		view.dispose();
		Assert.equals(0, listeners(other));
	}

	static function show(view:GraphaxeView, window:lime.ui.Window):Void
	{
		var stage:openfl.display.Stage = Type.createEmptyInstance(openfl.display.Stage);
		stage.window = cast window;
		@:privateAccess stage.__eventMap = null;
		view.stage = stage;
		view.dispatchEvent(new openfl.events.Event(openfl.events.Event.ADDED_TO_STAGE));
	}

	static function listeners(window:lime.ui.Window):Int
	{
		return @:privateAccess window.onRenderContextLost.__listeners.length + @:privateAccess window.onRenderContextRestored.__listeners.length;
	}

	static function fakeWindow():lime.ui.Window
	{
		var window:lime.ui.Window = Type.createEmptyInstance(lime.ui.Window);
		window.__width = 32;
		window.__height = 32;
		window.__scale = 1.0;
		window.onRenderContextLost = new lime.app.Event<Void->Void>();
		window.onRenderContextRestored = new lime.app.Event<lime.graphics.RenderContext->Void>();
		return window;
	}
	#else
	public function testNeedsOpenFL():Void Assert.pass();
	#end
}
