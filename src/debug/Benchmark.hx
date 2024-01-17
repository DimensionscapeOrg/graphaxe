package debug;

import gx.errors.StateError;
import haxe.ds.StringMap;
import haxe.Timer;

class Benchmark {
	private static var _benchmarks:StringMap<Float> = new StringMap();

	public static function start(key:String):Void {
		_benchmarks.set(key, Timer.stamp());
	}

	public static function end(key:String, log:Bool = true, clear:Bool = true):Float {
		if (!_benchmarks.exists(key)) {
			throw new StateError('Missing start time for $key');
		}

		var ret:Float = Timer.stamp() - _benchmarks.get(key);

		if (clear) {
			_benchmarks.remove(key);
		}

		if (log) {
			trace('$key elapsed time: $ret');
		}

		return ret;
	}

	public static function measure(name:String, operation:Void->Void, log:Bool = true):Float {
		var startedAt:Float = Timer.stamp();
		operation();
		var elapsed:Float = Timer.stamp() - startedAt;
		if (log) {
			trace('$name elapsed time: $elapsed');
		}
		return elapsed;
	}

	public static function sample(
		name:String,
		iterations:Int,
		operation:Void->Void,
		?reset:Void->Void,
		warmup:Int = 0,
		log:Bool = true
	):BenchmarkStats {
		for (i in 0...warmup) {
			if (reset != null) {
				reset();
			}
			operation();
		}

		var samples:Array<Float> = [];
		for (i in 0...iterations) {
			if (reset != null) {
				reset();
			}

			var startedAt:Float = Timer.stamp();
			operation();
			samples.push(Timer.stamp() - startedAt);
		}

		var stats:BenchmarkStats = BenchmarkStats.fromSamples(name, samples);
		if (log) {
			trace(stats.toSummaryString());
		}

		return stats;
	}
}
