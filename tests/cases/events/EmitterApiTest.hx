package cases.events;

import gx.events.Event;
import gx.events.EventDispatcher;
import utest.Assert;
import utest.Test;

class EmitterApiTest extends Test
{
	public function testEventLaneOnOffOnceAndPriorityWork():Void
	{
		var emitter = new EventDispatcher();
		var order:Array<String> = [];
		var removed = function(event:Event):Void
		{
			order.push("removed");
		};

		emitter.events.on(Event.CHANGE, function(event:Event):Void
		{
			order.push("normal");
		});
		emitter.events.on(Event.CHANGE, removed);
		emitter.events.off(Event.CHANGE, removed);
		emitter.events.on(Event.CHANGE, function(event:Event):Void
		{
			order.push("prepended");
		}, 1);
		emitter.events.once(Event.CHANGE, function(event:Event):Void
		{
			order.push("once");
		});

		Assert.isTrue(emitter.dispatchEventWith(Event.CHANGE));
		Assert.isTrue(emitter.dispatchEventWith(Event.CHANGE));

		Assert.same(["prepended", "normal", "once", "prepended", "normal"], order);
	}
}
