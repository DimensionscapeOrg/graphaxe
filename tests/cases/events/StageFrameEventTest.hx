package cases.events;

import gx.display.Sprite;
import gx.display.Stage;
import gx.events.EnterFrameEvent;
import gx.events.Event;
import gx.runtime.UpdatePhaseMetrics;
import utest.Assert;
import utest.Test;

private class ThrownValue
{
	public function new() {}
}

/**
 * The stage's per-frame registry: an object on stage is called for `ENTER_FRAME` and `RENDER` from its first
 * listener of that type to its last, and only while it is on stage. One event object serves every frame.
 */
@:access(gx.display.Stage)
class StageFrameEventTest extends Test
{
	private var stage:Stage;
	private var metrics:UpdatePhaseMetrics;

	public function setup():Void
	{
		stage = new Stage(100, 100);
		metrics = new UpdatePhaseMetrics();
	}

	private function frame(seconds:Float = 0.25):Int
	{
		stage.advanceEnterFrame(seconds, metrics);
		return metrics.enterFrameListenerCount;
	}

	public function testEnterFrameReachesAnObjectFromItsFirstListenerToItsLast():Void
	{
		var sprite = new Sprite();
		stage.addChild(sprite);
		var calls:Array<String> = [];
		var first = function(_:Event):Void calls.push("first");
		var second = function(_:Event):Void calls.push("second");

		Assert.equals(0, frame());
		sprite.addEventListener(Event.ENTER_FRAME, first);
		sprite.addEventListener(Event.ENTER_FRAME, second);
		Assert.equals(1, frame());
		Assert.same(["first", "second"], calls);

		sprite.removeEventListener(Event.ENTER_FRAME, first);
		calls = [];
		Assert.equals(1, frame());
		Assert.same(["second"], calls);

		sprite.removeEventListener(Event.ENTER_FRAME, second);
		calls = [];
		Assert.equals(0, frame());
		Assert.same([], calls);
	}

	public function testEnterFrameFollowsTheObjectOnAndOffTheStage():Void
	{
		var container = new Sprite();
		var sprite = new Sprite();
		var calls = 0;
		sprite.addEventListener(Event.ENTER_FRAME, function(_:Event):Void calls++);

		Assert.equals(0, frame());
		container.addChild(sprite);
		Assert.equals(0, frame());
		stage.addChild(container);
		Assert.equals(1, frame());
		Assert.equals(1, calls);

		container.removeFromParent();
		Assert.equals(0, frame());
		Assert.equals(1, calls);

		stage.addChild(container);
		Assert.equals(1, frame());
		Assert.equals(2, calls);

		sprite.dispose();
		Assert.equals(0, frame());
		Assert.equals(2, calls);
	}

	public function testOneFrameEventServesEveryFrame():Void
	{
		var sprite = new Sprite();
		stage.addChild(sprite);
		var events:Array<EnterFrameEvent> = [];
		var times:Array<Float> = [];
		sprite.addEventListener(EnterFrameEvent.ENTER_FRAME, function(event:EnterFrameEvent):Void
		{
			events.push(event);
			times.push(event.passedTime);
			Assert.equals(event.passedTime, event.data);
			Assert.equals(sprite, event.target);
			Assert.equals(sprite, event.currentTarget);
			Assert.isFalse(event.bubbles);
		});

		frame(0.25);
		frame(0.5);
		Assert.equals(2, events.length);
		Assert.equals(events[0], events[1]);
		Assert.same([0.25, 0.5], times);
	}

	public function testChangesDuringAFrameTakeEffectNextFrame():Void
	{
		var first = new Sprite();
		var second = new Sprite();
		var third = new Sprite();
		stage.addChild(first);
		stage.addChild(second);
		stage.addChild(third);
		var calls:Array<String> = [];
		var thirdListener = function(_:Event):Void calls.push("third");
		var firstListener:Event->Void = null;
		firstListener = function(_:Event):Void
		{
			calls.push("first");
			// Juggler and RenderView take themselves off this way.
			first.removeEventListener(Event.ENTER_FRAME, firstListener);
			third.addEventListener(Event.ENTER_FRAME, thirdListener);
		};
		first.addEventListener(Event.ENTER_FRAME, firstListener);
		second.addEventListener(Event.ENTER_FRAME, function(_:Event):Void calls.push("second"));

		Assert.equals(2, frame());
		Assert.same(["first", "second"], calls);

		calls = [];
		Assert.equals(2, frame());
		Assert.same(["second", "third"], calls);
	}

	public function testThrowingFrameListenerReachesTheCallerAndTheNextFrameRuns():Void
	{
		var first = new Sprite();
		var second = new Sprite();
		stage.addChild(first);
		stage.addChild(second);
		var thrown = new ThrownValue();
		var throwing = true;
		var calls:Array<String> = [];
		first.addEventListener(Event.ENTER_FRAME, function(_:Event):Void
		{
			calls.push("first");
			if (throwing) throw thrown;
		});
		second.addEventListener(Event.ENTER_FRAME, function(_:Event):Void calls.push("second"));

		var caught:Dynamic = null;
		try
		{
			frame();
		}
		catch (error:Dynamic)
		{
			caught = error;
		}
		Assert.equals(thrown, caught);
		Assert.same(["first"], calls);

		throwing = false;
		calls = [];
		Assert.equals(2, frame());
		Assert.same(["first", "second"], calls);
	}

	public function testEveryWayOfAddingOrRemovingAListenerKeepsTheRegistry():Void
	{
		var sprite = new Sprite();
		stage.addChild(sprite);
		var calls = 0;
		var listener = function(_:Event):Void calls++;

		// removeEventListeners, for every type or for one.
		sprite.addEventListener(Event.ENTER_FRAME, listener);
		sprite.removeEventListeners();
		Assert.equals(0, frame());
		sprite.addEventListener(Event.ENTER_FRAME, listener);
		sprite.removeEventListeners(Event.ENTER_FRAME);
		Assert.equals(0, frame());

		// A subscription cancelled, and a listener with a priority.
		var subscription = sprite.events.on(Event.ENTER_FRAME, listener, 5);
		Assert.equals(1, frame());
		subscription.cancel();
		Assert.equals(0, frame());

		// A listener for one frame only.
		sprite.events.once(Event.ENTER_FRAME, listener);
		Assert.equals(1, frame());
		Assert.equals(0, frame());
		Assert.equals(2, calls);

		// RENDER too.
		sprite.addEventListener(Event.RENDER, listener);
		Assert.equals(1, stage._renderListeners.length);
		sprite.removeEventListeners();
		Assert.equals(0, stage._renderListeners.length);
	}

	public function testRenderReachesAnObjectFromItsFirstListenerToItsLast():Void
	{
		var container = new Sprite();
		var sprite = new Sprite();
		container.addChild(sprite);
		var calls = 0;
		var events:Array<Event> = [];
		var listener = function(event:Event):Void
		{
			calls++;
			events.push(event);
			Assert.equals(Event.RENDER, event.type);
		};
		sprite.addEventListener(Event.RENDER, listener);

		stage.advanceRender();
		Assert.equals(0, calls);

		stage.addChild(container);
		stage.advanceRender();
		stage.advanceRender();
		Assert.equals(2, calls);
		Assert.equals(events[0], events[1]);

		container.removeFromParent();
		stage.advanceRender();
		Assert.equals(2, calls);

		stage.addChild(container);
		Assert.equals(1, stage._renderListeners.length);
		sprite.removeEventListener(Event.RENDER, listener);
		// Nothing else tells an object kept on the list from one taken off: it would just be called for nothing.
		Assert.equals(0, stage._renderListeners.length);
		stage.advanceRender();
		Assert.equals(2, calls);

		// A first listener added on stage.
		sprite.addEventListener(Event.RENDER, listener);
		Assert.equals(1, stage._renderListeners.length);
		stage.advanceRender();
		Assert.equals(3, calls);
	}
}
