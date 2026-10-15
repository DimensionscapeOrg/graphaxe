package cases.events;

import gx.events.EventDispatcher;
import gx.events.Signal0;
import gx.events.Signal1;
import gx.events.Signal2;
import utest.Assert;
import utest.Test;

class SignalTest extends Test
{
	private static inline var PING:Signal0 = "ping";
	private static inline var MISSING:Signal0 = "missing";
	private static inline var VALUE:Signal1<Int> = "value";
	private static inline var SUM:Signal2<Int, Int> = "sum";

	public function testTypedSignalsEmitAndOnceWork():Void
	{
		var emitter = new EventDispatcher();
		var pingCount = 0;
		var lastValue = 0;
		var lastSum = 0;

		Assert.isFalse(emitter.events.has(PING));

		emitter.events.on(PING, function():Void pingCount++);
		emitter.events.once(VALUE, function(value:Int):Void lastValue = value);
		emitter.events.on(SUM, function(a:Int, b:Int):Void lastSum = a + b);

		Assert.isTrue(emitter.events.emit(PING));
		Assert.isTrue(emitter.events.emit(VALUE, 7));
		Assert.isTrue(emitter.events.emit(SUM, 3, 4));
		Assert.isFalse(emitter.events.emit(MISSING));
		Assert.isTrue(emitter.events.has(PING));

		emitter.events.emit(VALUE, 11);

		Assert.equals(1, pingCount);
		Assert.equals(7, lastValue);
		Assert.equals(7, lastSum);
	}

	public function testSignalMutationDoesNotAffectCurrentEmitCycle():Void
	{
		var emitter = new EventDispatcher();
		var order:Array<String> = [];
		var second:Void->Void = null;
		var added = function():Void
		{
			order.push("added");
		};
		var prepended = function():Void
		{
			order.push("prepended");
		};
		var first = function():Void
		{
			order.push("first");
			emitter.events.off(PING, second);
			emitter.events.on(PING, prepended, 1);
			emitter.events.on(PING, added);
		};
		second = function():Void
		{
			order.push("second");
		};

		emitter.events.on(PING, first);
		emitter.events.on(PING, second);

		emitter.events.emit(PING);
		emitter.events.emit(PING);

		Assert.same(["first", "second", "prepended", "first", "added"], order);
	}
}
