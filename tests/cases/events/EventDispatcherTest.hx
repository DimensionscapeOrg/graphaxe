package cases.events;

import gx.events.Event;
import gx.events.EventDispatcher;
import utest.Assert;
import utest.Test;

class EventDispatcherTest extends Test
{
	public function testEventFlagsAndDispatchHelpersPopulateContext():Void
	{
		var dispatcher = new EventDispatcher();
		var received:Event = null;
		var calls = 0;
		var listener = function(event:Event):Void
		{
			calls++;
			received = event;
		};

		dispatcher.addEventListener(Event.CHANGE, listener);
		dispatcher.addEventListener(Event.CHANGE, listener);
		dispatcher.dispatch(Event.CHANGE, "payload");

		Assert.equals(1, calls);
		Assert.equals(Event.CHANGE, received.type);
		Assert.equals("payload", received.data);
		Assert.equals(dispatcher, received.target);
		Assert.equals(dispatcher, received.currentTarget);
		Assert.isTrue(dispatcher.hasEventListener(Event.CHANGE));

		var stopped = new Event(Event.COMPLETE, true);
		stopped.stopImmediatePropagation();

		Assert.isTrue(stopped.get_stopsPropagation());
		Assert.isTrue(stopped.get_stopsImmediatePropagation());

		dispatcher.removeEventListener(Event.CHANGE, listener);
		Assert.isFalse(dispatcher.hasEventListener(Event.CHANGE));

		dispatcher.dispatchEventWith(Event.CHANGE, false, "ignored");
		Assert.equals(1, calls);
	}

	public function testSnapshotRemovalAndImmediatePropagationWork():Void
	{
		var dispatcher = new EventDispatcher();
		var order:Array<String> = [];
		var second:Event->Void = null;
		var first = function(event:Event):Void
		{
			order.push("first");
			dispatcher.removeEventListener(Event.CHANGE, second);
		};
		second = function(event:Event):Void
		{
			order.push("second");
		};

		dispatcher.addEventListener(Event.CHANGE, first);
		dispatcher.addEventListener(Event.CHANGE, second);
		dispatcher.dispatchEventWith(Event.CHANGE);
		dispatcher.dispatchEventWith(Event.CHANGE);

		Assert.same(["first", "second", "first"], order);

		order = [];
		dispatcher.removeEventListeners();
		dispatcher.addEventListener(Event.COMPLETE, function(event:Event):Void
		{
			order.push("stop");
			event.stopImmediatePropagation();
		});
		dispatcher.addEventListener(Event.COMPLETE, function(event:Event):Void
		{
			order.push("late");
		});

		var completion = new Event(Event.COMPLETE);
		dispatcher.dispatchEvent(completion);

		Assert.same(["stop"], order);
		Assert.isTrue(completion.get_stopsPropagation());
		Assert.isTrue(completion.get_stopsImmediatePropagation());
	}
}
