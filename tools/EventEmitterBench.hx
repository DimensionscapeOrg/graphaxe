import emitter.Emitter;
import gx.events.Event;
import gx.events.EventDispatcher;
import gx.events.EventType;
import gx.events.Signal0;
import gx.events.Signal1;
import haxe.Timer;

private typedef BenchCase = {
	var label:String;
	var runner:Int->Void;
}

private class BenchNode extends EventDispatcher
{
	public var eventParent:BenchNode;

	public function new(?eventParent:BenchNode)
	{
		super();
		this.eventParent = eventParent;
	}

	public override function getEventParent():Null<Emitter>
	{
		return eventParent;
	}
}

class EventEmitterBench
{
	private static inline var WARMUP_ITERATIONS = 200000;
	private static inline var MEASURE_ITERATIONS = 2000000;
	private static inline var RUNS = 5;

	private static inline var CHANGE:EventType<Event> = "change";
	private static inline var PING:Signal0 = "ping";
	private static inline var VALUE:Signal1<Int> = "value";

	private static var sink:Int = 0;

	public static function main():Void
	{
		printLine("Event dispatcher microbenchmark");
		printLine("target=" + targetName() + " warmup=" + WARMUP_ITERATIONS + " iterations=" + MEASURE_ITERATIONS + " runs=" + RUNS);
		printLine("");

		for (benchCase in buildCases()) {
			runCase(benchCase);
		}

		printLine("");
		printLine("sink=" + sink);
	}

	private static function buildCases():Array<BenchCase>
	{
		var cases = new Array<BenchCase>();

		cases.push({
			label: "signal0 emit x1 listener",
			runner: buildSignal0Runner(1)
		});

		cases.push({
			label: "signal1 emit x1 listener",
			runner: buildSignal1Runner(1)
		});

		cases.push({
			label: "signal1 emit x4 listeners",
			runner: buildSignal1Runner(4)
		});

		cases.push({
			label: "event dispatch reused x1 listener",
			runner: buildEventDispatchRunner(1)
		});

		cases.push({
			label: "event dispatchWith x1 listener",
			runner: buildEventDispatchWithRunner(1)
		});

		cases.push({
			label: "compat dispatcher dispatch x1 listener",
			runner: buildCompatDispatchRunner(1)
		});

		cases.push({
			label: "event bubble depth3 x3 listeners",
			runner: buildBubbleRunner()
		});

		return cases;
	}

	private static function buildSignal0Runner(listenerCount:Int):Int->Void
	{
		var emitter = new EventDispatcher();
		for (_ in 0...listenerCount) {
			emitter.events.on(PING, function():Void
			{
				sink++;
			});
		}

		return function(iterations:Int):Void
		{
			for (_ in 0...iterations) {
				emitter.events.emit(PING);
			}
		};
	}

	private static function buildSignal1Runner(listenerCount:Int):Int->Void
	{
		var emitter = new EventDispatcher();
		for (_ in 0...listenerCount) {
			emitter.events.on(VALUE, function(value:Int):Void
			{
				sink += value;
			});
		}

		return function(iterations:Int):Void
		{
			for (_ in 0...iterations) {
				emitter.events.emit(VALUE, 1);
			}
		};
	}

	private static function buildEventDispatchRunner(listenerCount:Int):Int->Void
	{
		var emitter = new EventDispatcher();
		for (_ in 0...listenerCount) {
			emitter.events.on(CHANGE, function(event:Event):Void
			{
				if (event.currentTarget != null) sink++;
			});
		}

		var event = new Event(CHANGE, false);

		return function(iterations:Int):Void
		{
			for (_ in 0...iterations) {
				emitter.dispatchEvent(event);
			}
		};
	}

	private static function buildEventDispatchWithRunner(listenerCount:Int):Int->Void
	{
		var emitter = new EventDispatcher();
		for (_ in 0...listenerCount) {
			emitter.events.on(CHANGE, function(event:Event):Void
			{
				if (event.currentTarget != null) sink++;
			});
		}

		return function(iterations:Int):Void
		{
			for (_ in 0...iterations) {
				emitter.dispatchEventWith(CHANGE);
			}
		};
	}

	private static function buildCompatDispatchRunner(listenerCount:Int):Int->Void
	{
		var dispatcher = new EventDispatcher();
		for (_ in 0...listenerCount) {
			dispatcher.addEventListener(CHANGE, function(event:Event):Void
			{
				if (event.currentTarget != null) sink++;
			});
		}

		var event = new Event(CHANGE, false);

		return function(iterations:Int):Void
		{
			for (_ in 0...iterations) {
				dispatcher.dispatchEvent(event);
			}
		};
	}

	private static function buildBubbleRunner():Int->Void
	{
		var root = new BenchNode();
		var middle = new BenchNode(root);
		var leaf = new BenchNode(middle);

		root.addEventListener(CHANGE, function(event:Event):Void
		{
			if (event.target == leaf) sink++;
		});

		middle.addEventListener(CHANGE, function(event:Event):Void
		{
			if (event.currentTarget == middle) sink++;
		});

		leaf.addEventListener(CHANGE, function(event:Event):Void
		{
			if (event.currentTarget == leaf) sink++;
		});

		var event = new Event(CHANGE, true);

		return function(iterations:Int):Void
		{
			for (_ in 0...iterations) {
				leaf.dispatchEvent(event);
			}
		};
	}

	private static function runCase(benchCase:BenchCase):Void
	{
		benchCase.runner(WARMUP_ITERATIONS);

		var samples = new Array<Float>();
		for (_ in 0...RUNS) {
			var start = Timer.stamp();
			benchCase.runner(MEASURE_ITERATIONS);
			samples.push(Timer.stamp() - start);
		}

		samples.sort(function(a:Float, b:Float):Int
		{
			return a < b ? -1 : (a > b ? 1 : 0);
		});

		var median = samples[Std.int(samples.length / 2)];
		var opsPerSecond = MEASURE_ITERATIONS / median;
		var nanosecondsPerOp = median * 1000000000.0 / MEASURE_ITERATIONS;

		printLine(padRight(benchCase.label, 34)
			+ " median=" + formatFloat(median * 1000.0, 3) + " ms"
			+ "  ops/s=" + formatFloat(opsPerSecond, 0)
			+ "  ns/op=" + formatFloat(nanosecondsPerOp, 2));
	}

	private static function printLine(value:String):Void
	{
		#if js
		js.Syntax.code("console.log({0})", value);
		#else
		Sys.println(value);
		#end
	}

	private static function padRight(value:String, width:Int):String
	{
		if (value.length >= width) return value;
		var result = value;
		while (result.length < width) {
			result += " ";
		}
		return result;
	}

	private static function formatFloat(value:Float, decimals:Int):String
	{
		var text = Std.string(value);
		var dotIndex = text.indexOf(".");
		if (decimals <= 0) {
			return dotIndex == -1 ? text : text.substr(0, dotIndex);
		}

		if (dotIndex == -1) {
			text += ".";
			dotIndex = text.length - 1;
		}

		var desiredLength = dotIndex + 1 + decimals;
		while (text.length < desiredLength) {
			text += "0";
		}

		return text.substr(0, desiredLength);
	}

	private static function targetName():String
	{
		#if cpp
		return "cpp";
		#elseif hl
		return "hl";
		#elseif neko
		return "neko";
		#elseif eval
		return "eval";
		#elseif js
		return "js";
		#else
		return "unknown";
		#end
	}
}
