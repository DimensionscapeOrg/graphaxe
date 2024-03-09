package cases.events;

import gx.events.EventEmitter;
import gx.events.Signal0;
import gx.events.Signal1;
import gx.events.Signal2;
import utest.Assert;
import utest.Test;

class EventEmitterSignalTest extends Test
{
	private static inline var PING:Signal0 = "ping";
	private static inline var VALUE:Signal1<Int> = "value";
	private static inline var SUM:Signal2<Int, Int> = "sum";

	public function testTypedSignalsEmitAndOnceWork():Void
	{
		var emitter = new EventEmitter();
		var pingCount = 0;
		var lastValue = 0;
		var lastSum = 0;

		Assert.isFalse(emitter.hasSignalListener(PING));

		emitter.on(PING, function():Void pingCount++);
		emitter.once(VALUE, function(value:Int):Void lastValue = value);
		emitter.on(SUM, function(a:Int, b:Int):Void lastSum = a + b);

		Assert.isTrue(emitter.emit(PING));
		Assert.isTrue(emitter.emit(VALUE, 7));
		Assert.isTrue(emitter.emit(SUM, 3, 4));
		Assert.isFalse(emitter.emitUntyped("missing"));
		Assert.isTrue(emitter.hasSignalListener(PING));

		emitter.emit(VALUE, 11);

		Assert.equals(1, pingCount);
		Assert.equals(7, lastValue);
		Assert.equals(7, lastSum);
	}

	public function testSignalMutationDoesNotAffectCurrentEmitCycle():Void
	{
		var emitter = new EventEmitter();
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
			emitter.off(PING, second);
			emitter.prepend(PING, prepended);
			emitter.on(PING, added);
		};
		second = function():Void
		{
			order.push("second");
		};

		emitter.on(PING, first);
		emitter.on(PING, second);

		emitter.emit(PING);
		emitter.emit(PING);

		Assert.same(["first", "second", "prepended", "first", "added"], order);
	}
}
