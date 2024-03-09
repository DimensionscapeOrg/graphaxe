package cases.events;

import gx.events.Event;
import gx.events.EventEmitter;
import utest.Assert;
import utest.Test;

private class TestNode extends EventEmitter
{
	public var label(default, null):String;
	public var parentNode:TestNode;

	public function new(label:String, ?parentNode:TestNode)
	{
		super();
		this.label = label;
		this.parentNode = parentNode;
	}

	override public function getEventParent():EventEmitter
	{
		return parentNode;
	}
}

class EventEmitterBubbleTest extends Test
{
	public function testBubblingTraversesParentsAndMaintainsTarget():Void
	{
		var root = new TestNode("root");
		var child = new TestNode("child", root);
		var order:Array<String> = [];

		child.on(Event.CHANGE, function(event:Event):Void
		{
			order.push('child:' + cast(event.currentTarget, TestNode).label);
		});
		root.on(Event.CHANGE, function(event:Event):Void
		{
			order.push('root:' + cast(event.currentTarget, TestNode).label);
		});

		var event = new Event(Event.CHANGE, true, "payload");
		var dispatched = child.dispatchEvent(event);

		Assert.isTrue(dispatched);
		Assert.same(["child:child", "root:root"], order);
		Assert.equals(child, event.target);
		Assert.equals(root, event.currentTarget);
		Assert.equals("payload", event.data);
	}

	public function testStopImmediatePropagationStopsRemainingListenersOnCurrentNode():Void
	{
		var emitter = new TestNode("solo");
		var order:Array<String> = [];

		emitter.on(Event.COMPLETE, function(event:Event):Void
		{
			order.push("first");
			event.stopImmediatePropagation();
		});
		emitter.on(Event.COMPLETE, function(event:Event):Void
		{
			order.push("second");
		});

		emitter.dispatchEventWith(Event.COMPLETE);

		Assert.same(["first"], order);
	}
}
