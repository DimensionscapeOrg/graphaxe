package cases.events;

import gx.events.Event;
import gx.events.EventDispatcher;
import utest.Assert;
import utest.Test;

private class MethodListener
{
	public var calls:Int = 0;

	public function new() {}

	public function onChange(event:Event):Void
	{
		calls++;
	}
}

private class ThrownValue
{
	public function new() {}
}

/**
 * The listener rules Graphaxe's controls rely on, on a plain dispatcher: one listener per function and type, the
 * order listeners run in, changes made while a dispatch runs, `hasEventListener` during a dispatch, a listener that
 * throws, payloads, targets and the return value.
 */
class EventDispatcherRulesTest extends Test
{
	public function testListenerAddedAgainKeepsItsPlaceAndRunsOnce():Void
	{
		var dispatcher = new EventDispatcher();
		var order:Array<String> = [];
		var first = function(_:Event):Void order.push("first");
		var second = function(_:Event):Void order.push("second");

		dispatcher.addEventListener(Event.CHANGE, first);
		dispatcher.addEventListener(Event.CHANGE, second);
		dispatcher.addEventListener(Event.CHANGE, first);
		dispatcher.dispatchEventWith(Event.CHANGE);
		Assert.same(["first", "second"], order);

		// One removal takes it out.
		dispatcher.removeEventListener(Event.CHANGE, first);
		order = [];
		dispatcher.dispatchEventWith(Event.CHANGE);
		Assert.same(["second"], order);
	}

	public function testMethodReadTwiceIsOneListener():Void
	{
		var dispatcher = new EventDispatcher();
		var target = new MethodListener();

		dispatcher.addEventListener(Event.CHANGE, target.onChange);
		dispatcher.addEventListener(Event.CHANGE, target.onChange);
		dispatcher.dispatchEventWith(Event.CHANGE);
		Assert.equals(1, target.calls);

		dispatcher.removeEventListener(Event.CHANGE, target.onChange);
		Assert.isFalse(dispatcher.hasEventListener(Event.CHANGE));
		dispatcher.dispatchEventWith(Event.CHANGE);
		Assert.equals(1, target.calls);
	}

	public function testListenersRunInTheOrderTheyWereAdded():Void
	{
		var dispatcher = new EventDispatcher();
		var order:Array<Int> = [];
		for (index in 0...4)
		{
			dispatcher.addEventListener(Event.CHANGE, function(event:Event):Void
			{
				order.push(index);
				if (index == 2) event.stopImmediatePropagation();
			});
		}

		dispatcher.dispatchEventWith(Event.CHANGE);
		Assert.same([0, 1, 2], order);
	}

	public function testRemovedDuringADispatchStillRunsAndAddedWaitsForTheNext():Void
	{
		var dispatcher = new EventDispatcher();
		var order:Array<String> = [];
		var second:Event->Void = function(_:Event):Void order.push("second");
		var third:Event->Void = function(_:Event):Void order.push("third");
		var first = function(_:Event):Void
		{
			order.push("first");
			dispatcher.removeEventListener(Event.CHANGE, second);
			dispatcher.addEventListener(Event.CHANGE, third);
		};

		dispatcher.addEventListener(Event.CHANGE, first);
		dispatcher.addEventListener(Event.CHANGE, second);
		dispatcher.dispatchEventWith(Event.CHANGE);
		Assert.same(["first", "second"], order);

		order = [];
		dispatcher.dispatchEventWith(Event.CHANGE);
		Assert.same(["first", "third"], order);
	}

	public function testListenerCanRemoveItselfAndAddItselfAgain():Void
	{
		var dispatcher = new EventDispatcher();
		var order:Array<String> = [];
		var once:Event->Void = null;
		once = function(_:Event):Void
		{
			order.push("once");
			dispatcher.removeEventListener(Event.CHANGE, once);
		};
		var again:Event->Void = null;
		again = function(_:Event):Void
		{
			order.push("again");
			dispatcher.removeEventListener(Event.CHANGE, again);
			dispatcher.addEventListener(Event.CHANGE, again);
		};
		var last = function(_:Event):Void order.push("last");

		dispatcher.addEventListener(Event.CHANGE, once);
		dispatcher.addEventListener(Event.CHANGE, again);
		dispatcher.addEventListener(Event.CHANGE, last);
		dispatcher.dispatchEventWith(Event.CHANGE);
		Assert.same(["once", "again", "last"], order);

		// Added again, it went to the end.
		order = [];
		dispatcher.dispatchEventWith(Event.CHANGE);
		Assert.same(["last", "again"], order);
	}

	public function testHasEventListenerAnswersAsThingsAreDuringADispatch():Void
	{
		var dispatcher = new EventDispatcher();
		var answers:Array<Bool> = [];
		var other:Event->Void = function(_:Event):Void {};
		var self:Event->Void = null;
		self = function(_:Event):Void
		{
			dispatcher.removeEventListener(Event.COMPLETE, other);
			answers.push(dispatcher.hasEventListener(Event.COMPLETE));
			dispatcher.removeEventListener(Event.COMPLETE, self);
			answers.push(dispatcher.hasEventListener(Event.COMPLETE));
			dispatcher.addEventListener(Event.CHANGE, other);
			answers.push(dispatcher.hasEventListener(Event.CHANGE));
		};

		dispatcher.addEventListener(Event.COMPLETE, self);
		dispatcher.addEventListener(Event.COMPLETE, other);
		dispatcher.dispatchEventWith(Event.COMPLETE);

		Assert.same([true, false, true], answers);
		Assert.isFalse(dispatcher.hasEventListener(Event.COMPLETE));
	}

	public function testThrowingListenerReachesTheCallerAndLeavesTheDispatcherWhole():Void
	{
		var dispatcher = new EventDispatcher();
		var thrown = new ThrownValue();
		var throwing = true;
		var order:Array<String> = [];
		var after:Event->Void = function(_:Event):Void order.push("after");
		dispatcher.addEventListener(Event.CHANGE, function(_:Event):Void
		{
			order.push("first");
			if (throwing) throw thrown;
			dispatcher.removeEventListener(Event.CHANGE, after);
		});
		dispatcher.addEventListener(Event.CHANGE, after);

		var caught:Dynamic = null;
		try
		{
			dispatcher.dispatchEventWith(Event.CHANGE);
		}
		catch (error:Dynamic)
		{
			caught = error;
		}
		Assert.equals(thrown, caught);
		Assert.same(["first"], order);

		// Still guarding its list: a listener removed during the next dispatch runs for it.
		throwing = false;
		order = [];
		dispatcher.dispatchEventWith(Event.CHANGE);
		Assert.same(["first", "after"], order);
		order = [];
		dispatcher.dispatchEventWith(Event.CHANGE);
		Assert.same(["first"], order);
	}

	public function testPayloadTargetAndReturnValue():Void
	{
		var dispatcher = new EventDispatcher();
		var received:Event = null;
		Assert.isFalse(dispatcher.dispatchEventWith(Event.CHANGE, false, "unheard"));

		dispatcher.addEventListener(Event.CHANGE, function(event:Event):Void
		{
			received = event;
			Assert.equals(dispatcher, event.target);
			Assert.equals(dispatcher, event.currentTarget);
		});
		Assert.isTrue(dispatcher.dispatchEventWith(Event.CHANGE, false, "payload"));
		Assert.equals("payload", received.data);
		Assert.equals(Event.CHANGE, received.type);

		var event = new Event(Event.CHANGE, false, 42);
		Assert.isTrue(dispatcher.dispatchEvent(event));
		Assert.equals(event, received);
		Assert.equals(42, event.data);
		Assert.isFalse(dispatcher.dispatchEvent(new Event(Event.COMPLETE)));
		Assert.isFalse(dispatcher.dispatchEvent(null));
	}

	public function testAnEventThatHasATargetKeepsIt():Void
	{
		var first = new EventDispatcher();
		var second = new EventDispatcher();
		var seen:Array<Dynamic> = [];
		first.addEventListener(Event.CHANGE, function(event:Event):Void seen.push(event.target));
		second.addEventListener(Event.CHANGE, function(event:Event):Void
		{
			seen.push(event.target);
			seen.push(event.currentTarget);
		});

		var event = new Event(Event.CHANGE);
		first.dispatchEvent(event);
		second.dispatchEvent(event);

		Assert.equals(3, seen.length);
		Assert.equals(first, seen[0]);
		Assert.equals(first, seen[1]);
		Assert.equals(second, seen[2]);
		Assert.equals(first, event.target);
	}

	public function testOnlyACancelableEventCanBePrevented():Void
	{
		var dispatcher = new EventDispatcher();
		dispatcher.addEventListener(Event.CHANGE, function(event:Event):Void event.preventDefault());

		var plain = new Event(Event.CHANGE);
		dispatcher.dispatchEvent(plain);
		Assert.isFalse(plain.cancelable);
		Assert.isFalse(plain.defaultPrevented);

		var cancelable = new Event(Event.CHANGE, false, null, true);
		dispatcher.dispatchEvent(cancelable);
		Assert.isTrue(cancelable.cancelable);
		Assert.isTrue(cancelable.defaultPrevented);
	}

	public function testRemoveEventListenersByTypeOrAll():Void
	{
		var dispatcher = new EventDispatcher();
		var calls = 0;
		var listener = function(_:Event):Void calls++;
		dispatcher.addEventListener(Event.CHANGE, listener);
		dispatcher.addEventListener(Event.COMPLETE, listener);

		dispatcher.removeEventListeners(Event.CHANGE);
		Assert.isFalse(dispatcher.hasEventListener(Event.CHANGE));
		Assert.isTrue(dispatcher.hasEventListener(Event.COMPLETE));

		dispatcher.addEventListener(Event.CHANGE, listener);
		dispatcher.removeEventListeners();
		Assert.isFalse(dispatcher.hasEventListener(Event.CHANGE));
		Assert.isFalse(dispatcher.hasEventListener(Event.COMPLETE));
		dispatcher.dispatchEventWith(Event.CHANGE);
		dispatcher.dispatchEventWith(Event.COMPLETE);
		Assert.equals(0, calls);

		// Usable again afterwards.
		dispatcher.addEventListener(Event.CHANGE, listener);
		dispatcher.dispatchEventWith(Event.CHANGE);
		Assert.equals(1, calls);
	}

	public function testAListenerForEmittersEventsHearsGraphaxeEvents():Void
	{
		var dispatcher = new EventDispatcher();
		var heard:emitter.Event = null;
		dispatcher.addEventListener(emitter.Event.CHANGE, function(event:emitter.Event):Void heard = event);

		var event = new Event(Event.CHANGE, false, "payload");
		dispatcher.dispatchEvent(event);
		Assert.equals(event, heard);
	}

	public function testCloneKeepsThePayload():Void
	{
		var event = new Event(Event.CHANGE, true, "payload", true);
		event.preventDefault();
		var copy:Event = cast event.clone();
		Assert.notEquals(event, copy);
		Assert.equals(Event.CHANGE, copy.type);
		Assert.isTrue(copy.bubbles);
		Assert.isTrue(copy.cancelable);
		Assert.isTrue(copy.defaultPrevented);
		Assert.equals("payload", copy.data);
	}
}
