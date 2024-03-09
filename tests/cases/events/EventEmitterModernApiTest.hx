package cases.events;

import gx.events.Event;
import gx.events.EventEmitter;
import utest.Assert;
import utest.Test;

class EventEmitterModernApiTest extends Test
{
	public function testEventLaneOnOffOnceAndPrependWork():Void
	{
		var emitter = new EventEmitter();
		var order:Array<String> = [];
		var removed = function(event:Event):Void
		{
			order.push("removed");
		};

		emitter.on(Event.CHANGE, function(event:Event):Void
		{
			order.push("normal");
		});
		emitter.on(Event.CHANGE, removed);
		emitter.off(Event.CHANGE, removed);
		emitter.prepend(Event.CHANGE, function(event:Event):Void
		{
			order.push("prepended");
		});
		emitter.once(Event.CHANGE, function(event:Event):Void
		{
			order.push("once");
		});

		Assert.isTrue(emitter.dispatchEventWith(Event.CHANGE));
		Assert.isTrue(emitter.dispatchEventWith(Event.CHANGE));

		Assert.same(["prepended", "normal", "once", "prepended", "normal"], order);
	}
}
