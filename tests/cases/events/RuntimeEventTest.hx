package cases.events;

import gx.display.DisplayObject;
import gx.display.IFocusable;
import gx.display.Sprite;
import gx.display.Stage;
import gx.events.Event;
import gx.events.KeyboardEvent;
import gx.events.PointerProcessor;
import gx.events.UncaughtErrorEvent;
import gx.events.UncaughtErrorPhase;
import gx.runtime.GraphaxeRuntime;
import gx.runtime.Window;
import utest.Assert;
import utest.Test;

private class FocusBox extends Sprite implements IFocusable
{
	public var isFocused(get, never):Bool;

	public function new(name:String)
	{
		super();
		this.name = name;
	}

	public function canReceiveFocus():Bool
	{
		return true;
	}

	private function get_isFocused():Bool
	{
		return stage != null && stage.focus == this;
	}
}

/**
 * What the runtime decides from its events: Tab moves focus unless a `KEY_DOWN` listener prevents it, an
 * uncaught error is left alone when a listener handles it, and a window made without its constructor still
 * dispatches.
 */
@:access(gx.runtime.GraphaxeRuntime)
@:access(gx.runtime.Window)
@:access(gx.events.EventDispatcher)
class RuntimeEventTest extends Test
{
	// A runtime as far as keys and errors need one, made the way the window tests make theirs.
	private static function createRuntime(stage:Stage):GraphaxeRuntime
	{
		var runtime = Type.createEmptyInstance(GraphaxeRuntime);
		runtime.__initEventDispatcher();
		runtime.disposed = false;
		runtime.faulted = false;
		runtime.stage = stage;
		stage.graphaxeRuntime = runtime;
		runtime.pointerProcessor = new PointerProcessor(stage);
		return runtime;
	}

	public function testTabMovesFocusUnlessAKeyDownListenerPreventsIt():Void
	{
		var stage = new Stage(100, 100);
		var first = new FocusBox("first");
		var second = new FocusBox("second");
		stage.addChild(first);
		stage.addChild(second);
		var runtime = createRuntime(stage);
		var log:Array<String> = [];
		var record = function(event:KeyboardEvent):Void
		{
			var target:DisplayObject = cast event.target;
			var current:DisplayObject = cast event.currentTarget;
			log.push(target.name + ">" + current.name + ":" + event.keyCode);
		};
		first.addEventListener(KeyboardEvent.KEY_DOWN, record);
		stage.name = "stage";
		stage.addEventListener(KeyboardEvent.KEY_DOWN, record);

		stage.focus = first;
		var tab = runtime.handleKey(9, true);
		Assert.same(["first>first:9", "first>stage:9"], log);
		Assert.equals(second, stage.focus);
		// The runtime used the key, and says so.
		Assert.isTrue(tab.defaultPrevented);

		var veto = function(event:KeyboardEvent):Void
		{
			if (event.keyCode == 9) event.preventDefault();
		};
		second.addEventListener(KeyboardEvent.KEY_DOWN, veto);
		tab = runtime.handleKey(9, true);
		Assert.equals(second, stage.focus);
		Assert.isTrue(tab.defaultPrevented);

		var letter = runtime.handleKey(65, true);
		Assert.isFalse(letter.defaultPrevented);
		Assert.isTrue(letter.cancelable);

		second.removeEventListener(KeyboardEvent.KEY_DOWN, veto);
		tab = runtime.handleKey(9, true, true);
		Assert.equals(first, stage.focus);
		Assert.isTrue(tab.defaultPrevented);

		// Releasing Tab moves nothing.
		var release = runtime.handleKey(9, false);
		Assert.equals(first, stage.focus);
		Assert.isFalse(release.defaultPrevented);
	}

	public function testAListenerCanHandleAnUncaughtError():Void
	{
		var runtime = createRuntime(new Stage(10, 10));
		var seen:UncaughtErrorEvent = null;
		runtime.addEventListener(UncaughtErrorEvent.UNCAUGHT_ERROR, function(event:UncaughtErrorEvent):Void
		{
			seen = event;
			Assert.isTrue(event.cancelable);
			Assert.isFalse(event.handled);
			Assert.equals(runtime, event.target);
			event.preventDefault();
		});

		runtime.handleUncaughtError(UncaughtErrorPhase.UPDATE, "boom");
		Assert.notNull(seen);
		Assert.isTrue(seen.handled);
		Assert.isTrue(seen.defaultPrevented);
		Assert.equals(UncaughtErrorPhase.UPDATE, seen.phase);
		Assert.equals(seen.error, seen.data);
		Assert.stringContains("boom", seen.error.message);
		Assert.equals(seen.error, runtime.fatalError);
		Assert.isFalse(runtime.faulted);
	}

	public function testHandleMarksAnUncaughtErrorHandledToo():Void
	{
		var runtime = createRuntime(new Stage(10, 10));
		var calls = 0;
		var listener:UncaughtErrorEvent->Void = null;
		listener = function(event:UncaughtErrorEvent):Void
		{
			calls++;
			event.handle();
			runtime.removeEventListener(UncaughtErrorEvent.UNCAUGHT_ERROR, listener);
			runtime.addEventListener(UncaughtErrorEvent.UNCAUGHT_ERROR, listener);
		};
		runtime.addEventListener(UncaughtErrorEvent.UNCAUGHT_ERROR, listener);

		runtime.handleUncaughtError(UncaughtErrorPhase.RENDER, new haxe.Exception("first"));
		runtime.handleUncaughtError(UncaughtErrorPhase.INPUT, new haxe.Exception("second"));
		Assert.equals(2, calls);
		Assert.isFalse(runtime.faulted);
		Assert.equals("first", runtime.fatalError.message);
	}

	public function testWindowMadeWithoutItsConstructorDispatches():Void
	{
		// As `Window.__registerExisting` makes a wrapper for a window Lime created.
		var window = Type.createEmptyInstance(Window);
		window.__initEventDispatcher();
		Assert.isFalse(window.hasEventListener(Event.ACTIVATE));

		var calls = 0;
		window.addEventListener(Event.ACTIVATE, function(event:Event):Void
		{
			calls++;
			Assert.equals(window, event.target);
		});
		Assert.isTrue(window.hasEventListener(Event.ACTIVATE));
		Assert.isTrue(window.dispatchEventWith(Event.ACTIVATE));
		Assert.equals(1, calls);
		Assert.equals(0, window.inputDispatchMark);

		window.removeEventListeners();
		Assert.isFalse(window.dispatchEventWith(Event.ACTIVATE));
		Assert.equals(1, calls);
	}
}
