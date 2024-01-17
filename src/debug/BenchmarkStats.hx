package debug;

import gx.utils.TimeTools;

class BenchmarkStats {
	public var name(default, null):String;
	public var iterations(default, null):Int;
	public var totalSeconds(default, null):Float;
	public var averageSeconds(default, null):Float;
	public var minimumSeconds(default, null):Float;
	public var maximumSeconds(default, null):Float;
	public var medianSeconds(default, null):Float;
	public var p95Seconds(default, null):Float;

	public function new(
		name:String,
		iterations:Int,
		totalSeconds:Float,
		averageSeconds:Float,
		minimumSeconds:Float,
		maximumSeconds:Float,
		medianSeconds:Float,
		p95Seconds:Float
	) {
		this.name = name;
		this.iterations = iterations;
		this.totalSeconds = totalSeconds;
		this.averageSeconds = averageSeconds;
		this.minimumSeconds = minimumSeconds;
		this.maximumSeconds = maximumSeconds;
		this.medianSeconds = medianSeconds;
		this.p95Seconds = p95Seconds;
	}

	public static function fromSamples(name:String, samples:Array<Float>):BenchmarkStats {
		if (samples == null || samples.length == 0) {
			return new BenchmarkStats(name, 0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0);
		}

		var sorted:Array<Float> = samples.copy();
		sorted.sort(function(a:Float, b:Float):Int {
			return a < b ? -1 : (a > b ? 1 : 0);
		});

		var total:Float = 0.0;
		for (sample in samples) {
			total += sample;
		}

		return new BenchmarkStats(
			name,
			samples.length,
			total,
			total / samples.length,
			sorted[0],
			sorted[sorted.length - 1],
			_percentile(sorted, 0.5),
			_percentile(sorted, 0.95)
		);
	}

	public inline function averageMilliseconds():Float {
		return TimeTools.secondsToMilliseconds(averageSeconds);
	}

	public inline function totalMilliseconds():Float {
		return TimeTools.secondsToMilliseconds(totalSeconds);
	}

	public inline function minimumMilliseconds():Float {
		return TimeTools.secondsToMilliseconds(minimumSeconds);
	}

	public inline function maximumMilliseconds():Float {
		return TimeTools.secondsToMilliseconds(maximumSeconds);
	}

	public inline function medianMilliseconds():Float {
		return TimeTools.secondsToMilliseconds(medianSeconds);
	}

	public inline function p95Milliseconds():Float {
		return TimeTools.secondsToMilliseconds(p95Seconds);
	}

	public function toSummaryString():String {
		return '${name}: avg ${_formatMilliseconds(averageSeconds)} ms | med ${_formatMilliseconds(medianSeconds)} ms | p95 ${_formatMilliseconds(p95Seconds)} ms | min ${_formatMilliseconds(minimumSeconds)} ms | max ${_formatMilliseconds(maximumSeconds)} ms | total ${_formatMilliseconds(totalSeconds)} ms';
	}

	private static function _percentile(sorted:Array<Float>, ratio:Float):Float {
		if (sorted.length == 0) {
			return 0.0;
		}

		if (sorted.length == 1) {
			return sorted[0];
		}

		var index:Float = (sorted.length - 1) * ratio;
		var lowerIndex:Int = Std.int(Math.floor(index));
		var upperIndex:Int = Std.int(Math.ceil(index));
		if (lowerIndex == upperIndex) {
			return sorted[lowerIndex];
		}

		var blend:Float = index - lowerIndex;
		return sorted[lowerIndex] + ((sorted[upperIndex] - sorted[lowerIndex]) * blend);
	}

	private static inline function _formatMilliseconds(seconds:Float):String {
		var milliseconds = TimeTools.secondsToMilliseconds(seconds);
		return Std.string(Math.round(milliseconds * 1000.0) / 1000.0);
	}
}
