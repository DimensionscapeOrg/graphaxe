package cases.events;

import gx.display.DisplayObject;
import gx.display.Sprite;
import gx.display.Stage;
import gx.events.Event;
import gx.events.FocusEvent;
import gx.events.MouseEvent;
import gx.events.ResizeEvent;
import support.Typing;
import utest.Assert;
import utest.Test;

/**
 * How events travel a display tree: `dispatchEvent` bubbling through parents, `dispatchBubbleEvent` (keyboard and
 * mouse), `dispatchBubble` payloads, stopping, a listener added further up while an event bubbles (`DropDown`),
 * the child-list events and focus events.
 */
class DisplayEventFlowTest extends Test
{
	private var root:Sprite;
	private var middle:Sprite;
	private var leaf:Sprite;
	private var log:Array<String>;

	public function setup():Void
	{
		root = new Sprite();
		middle = new Sprite();
		leaf = new Sprite();
		root.name = "root";
		middle.name = "middle";
		leaf.name = "leaf";
		root.addChild(middle);
		middle.addChild(leaf);
		log = [];
	}

	private function record(label:String):Event->Void
	{
		return function(event:Event):Void
		{
			var target:DisplayObject = event.target;
			var current:DisplayObject = event.currentTarget;
			log.push(label + ":" + target.name + ">" + current.name);
		};
	}

	public function testBubblingEventSetsItsTargetOnceAndCurrentTargetWhereItIsHeard():Void
	{
		leaf.addEventListener(Event.CHANGE, record("leaf"));
		root.addEventListener(Event.CHANGE, record("root"));

		var event = new Event(Event.CHANGE, true, "payload");
		Assert.isTrue(leaf.dispatchEvent(event));
		Assert.same(["leaf:leaf>leaf", "root:leaf>root"], log);
		Assert.equals(leaf, event.target);
		Assert.equals(root, event.currentTarget);
		Assert.equals("payload", event.data);

		var unheard = new Event(Event.COMPLETE, true);
		Assert.isFalse(leaf.dispatchEvent(unheard));
		Assert.equals(leaf, unheard.target);
		Assert.isNull(unheard.currentTarget);
	}

	public function testNonBubblingEventStaysWhereItIsDispatched():Void
	{
		leaf.addEventListener(Event.CHANGE, record("leaf"));
		root.addEventListener(Event.CHANGE, record("root"));

		Assert.isTrue(leaf.dispatchEventWith(Event.CHANGE));
		Assert.same(["leaf:leaf>leaf"], log);
		Assert.isFalse(middle.dispatchEventWith(Event.CHANGE));
		Assert.same(["leaf:leaf>leaf"], log);
	}

	public function testStopPropagationLetsTheObjectFinish():Void
	{
		leaf.addEventListener(Event.CHANGE, function(event:Event):Void
		{
			log.push("leaf first");
			event.stopPropagation();
		});
		leaf.addEventListener(Event.CHANGE, function(_:Event):Void log.push("leaf second"));
		root.addEventListener(Event.CHANGE, function(_:Event):Void log.push("root"));

		leaf.dispatchEventWith(Event.CHANGE, true);
		Assert.same(["leaf first", "leaf second"], log);
	}

	public function testStopImmediatePropagationStopsAtOnce():Void
	{
		leaf.addEventListener(Event.CHANGE, function(event:Event):Void
		{
			log.push("leaf first");
			event.stopImmediatePropagation();
		});
		leaf.addEventListener(Event.CHANGE, function(_:Event):Void log.push("leaf second"));
		root.addEventListener(Event.CHANGE, function(_:Event):Void log.push("root"));

		leaf.dispatchEventWith(Event.CHANGE, true);
		Assert.same(["leaf first"], log);
	}

	public function testListenerAddedFurtherUpRunsForTheEventOnItsWay():Void
	{
		// DropDown opens from a pointer listener and adds the stage's listener while the event is still bubbling.
		var lateHere = function(_:Event):Void log.push("late leaf");
		var lateRoot = function(_:Event):Void log.push("late root");
		leaf.addEventListener(Event.TRIGGERED, function(_:Event):Void
		{
			log.push("leaf");
			leaf.addEventListener(Event.TRIGGERED, lateHere);
			root.addEventListener(Event.TRIGGERED, lateRoot);
		});

		leaf.dispatchEventWith(Event.TRIGGERED, true);
		Assert.same(["leaf", "late root"], log);

		log = [];
		leaf.dispatchEventWith(Event.TRIGGERED, true);
		Assert.same(["leaf", "late leaf", "late root"], log);
	}

	public function testListenerRemovedFurtherUpDoesNotRun():Void
	{
		var rootListener = function(_:Event):Void log.push("root");
		root.addEventListener(Event.CHANGE, rootListener);
		leaf.addEventListener(Event.CHANGE, function(_:Event):Void
		{
			log.push("leaf");
			root.removeEventListener(Event.CHANGE, rootListener);
		});

		leaf.dispatchEventWith(Event.CHANGE, true);
		Assert.same(["leaf"], log);
	}

	public function testDispatchBubbleEventWalksEveryParentAndTakesTheTarget():Void
	{
		leaf.addEventListener(Event.CHANGE, record("leaf"));
		root.addEventListener(Event.CHANGE, record("root"));

		// It goes up whatever `bubbles` says, and the event is this object's even if it was dispatched before.
		var event = new Event(Event.CHANGE, false);
		root.dispatchEvent(event);
		Assert.equals(root, event.target);
		log = [];

		leaf.dispatchBubbleEvent(event);
		Assert.same(["leaf:leaf>leaf", "root:leaf>root"], log);
		Assert.equals(leaf, event.target);
		Assert.equals(root, event.currentTarget);

		// Stopped on the way.
		log = [];
		middle.addEventListener(Event.CHANGE, function(event:Event):Void event.stopPropagation());
		leaf.dispatchBubbleEvent(new Event(Event.CHANGE));
		Assert.same(["leaf:leaf>leaf"], log);
	}

	public function testDispatchBubbleCarriesItsPayload():Void
	{
		var received:Event = null;
		root.addEventListener(Event.TRIGGERED, function(event:Event):Void received = event);

		leaf.dispatchBubble(Event.TRIGGERED, "row");
		Assert.notNull(received);
		Assert.equals("row", received.data);
		Assert.equals(leaf, received.target);
		Assert.isTrue(received.bubbles);
	}

	public function testChildListEventsReachTheChild():Void
	{
		var stage = new Stage(100, 100);
		var child = new Sprite();
		var grandChild = new Sprite();
		child.addChild(grandChild);
		var seen:Array<String> = [];
		for (type in [Event.ADDED, Event.ADDED_TO_STAGE, Event.REMOVED, Event.REMOVED_FROM_STAGE])
		{
			child.addEventListener(type, function(event:Event):Void seen.push("child " + event.type + (event.target == child ? "" : " (wrong target)")));
			grandChild.addEventListener(type, function(event:Event):Void seen.push("grandChild " + event.type));
		}

		stage.addChild(child);
		Assert.same(["child added", "child addedToStage", "grandChild addedToStage"], seen);

		seen = [];
		child.removeFromParent();
		Assert.same(["child removed", "child removedFromStage", "grandChild removedFromStage"], seen);
	}

	public function testAnObjectHearsOnceThatItReachedTheStage():Void
	{
		var stage = new Stage(100, 100);
		var other = new Sprite();
		stage.addChild(other);
		var added = new Sprite();
		added.name = "added";
		for (object in [root, middle, leaf, added])
		{
			object.addEventListener(Event.ADDED_TO_STAGE, function(_:Event):Void log.push(object.name));
		}
		// What a screen does as it comes on the stage: makes its children, and moves one that was there
		root.addEventListener(Event.ADDED_TO_STAGE, function(_:Event):Void
		{
			root.addChildAt(added, 0);
			other.addChild(leaf);
		});

		stage.addChild(root);
		Assert.same(["root", "added", "leaf", "middle"], log);

		// Again when it comes back
		log = [];
		root.removeFromParent();
		stage.addChild(root);
		Assert.same(["root", "added", "middle"], log);
	}

	public function testAnObjectTakenOffAtOnceIsNotToldItReachedTheStage():Void
	{
		var stage = new Stage(100, 100);
		root.addEventListener(Event.ADDED, function(_:Event):Void root.removeFromParent());
		for (object in [root, middle, leaf]) object.addEventListener(Event.ADDED_TO_STAGE, function(_:Event):Void log.push(object.name));
		stage.addChild(root);
		Assert.isNull(root.stage);
		Assert.same([], log);

		// Nor one that the objects above it take off as they are told
		var top = new Sprite();
		top.addChild(middle);
		top.addEventListener(Event.ADDED_TO_STAGE, function(_:Event):Void top.removeChildren());
		stage.addChild(top);
		Assert.same([], log);
	}

	public function testBroadcastReachesEveryListeningDescendant():Void
	{
		var received:Array<String> = [];
		var payloads:Array<Dynamic> = [];
		for (object in [root, middle, leaf])
		{
			if (object == middle) continue;
			object.addEventListener(Event.CHANGE, function(event:Event):Void
			{
				var target:DisplayObject = event.target;
				received.push(target.name);
				payloads.push(event.data);
			});
		}

		root.broadcast(Event.CHANGE, "all");
		Assert.same(["root", "leaf"], received);
		Assert.same(["all", "all"], payloads);
	}

	public function testABroadcastEventIsTheOneEachListenerIsGiven():Void
	{
		var event = new ResizeEvent(320, 200);
		var received:Array<Event> = [];
		for (object in [root, leaf])
		{
			object.addEventListener(ResizeEvent.RESIZE, function(event:ResizeEvent):Void
			{
				received.push(event);
				var target:DisplayObject = event.target;
				log.push(target.name + " " + event.width);
				event.stopImmediatePropagation(); // here only
			});
		}
		root.broadcastEvent(event);
		Assert.same(["root 320", "leaf 320"], log);
		for (one in received) Assert.isTrue(one == event);
		Assert.isFalse(event.propagationStopped);
	}

	public function testAnEventHandedOnToABroadcastGoesOnAsItWas():Void
	{
		var source = new Sprite();
		source.name = "source";
		source.addEventListener(Event.CHANGE, function(event:Event):Void root.broadcastEvent(event));
		source.addEventListener(Event.CHANGE, record("after"));
		leaf.addEventListener(Event.CHANGE, record("leaf"));
		leaf.addEventListener(Event.CHANGE, function(event:Event):Void event.preventDefault());

		var event = new Event(Event.CHANGE, false, null, true);
		source.dispatchEvent(event);
		Assert.same(["leaf:leaf>leaf", "after:source>source"], log);
		Assert.isTrue(event.defaultPrevented);
	}

	public function testOnlyTypesOfPlainEventsAreDispatchedByType():Void
	{
		var sprite = new Sprite();
		var custom = "custom";
		Assert.isTrue(Typing.compiles(sprite.dispatch(Event.CHANGE)));
		Assert.isTrue(Typing.compiles(sprite.dispatch(custom, 5, true)));
		Assert.isTrue(Typing.compiles(sprite.dispatchBubble(Event.TRIGGERED, "row")));
		// Their listeners read what a plain event doesn't have
		Assert.isFalse(Typing.compiles(sprite.dispatch(MouseEvent.CLICK)));
		Assert.isFalse(Typing.compiles(sprite.dispatchBubble(MouseEvent.CLICK)));
	}

	public function testFocusEventsNameTheOtherObject():Void
	{
		var stage = new Stage(100, 100);
		var first = new Sprite();
		var second = new Sprite();
		first.name = "first";
		second.name = "second";
		stage.addChild(first);
		stage.addChild(second);
		var seen:Array<String> = [];
		for (object in [first, second])
		{
			object.addEventListener(FocusEvent.FOCUS_IN, function(event:FocusEvent):Void
				seen.push(object.name + " in from " + (event.relatedObject == null ? "nothing" : event.relatedObject.name)));
			object.addEventListener(FocusEvent.FOCUS_OUT, function(event:FocusEvent):Void
				seen.push(object.name + " out to " + (event.relatedObject == null ? "nothing" : event.relatedObject.name)));
		}

		stage.focus = first;
		stage.focus = second;
		stage.focus = null;
		Assert.same(["first in from nothing", "first out to second", "second in from first", "second out to nothing"], seen);
	}
}
