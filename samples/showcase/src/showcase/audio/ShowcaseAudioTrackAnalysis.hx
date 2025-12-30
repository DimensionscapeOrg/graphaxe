package showcase.audio;

import gx.audio.Sound;
import lime.media.AudioBuffer;

@:access(gx.audio.Sound)
class ShowcaseAudioTrackAnalysis
{
	private static inline final DEFAULT_FRAME_RATE:Float = 60.0;
	private static inline final DEFAULT_BAND_COUNT:Int = 16;
	private static inline final DEFAULT_FFT_SIZE:Int = 1024;
	private static inline final MIN_FREQUENCY:Float = 34.0;
	private static inline final MAX_FREQUENCY:Float = 14000.0;
	private static inline final EPSILON:Float = 0.000001;

	public var bandCount(default, null):Int;
	public var duration(default, null):Float;
	public var frameRate(default, null):Float;
	public var usesDecodedPcm(default, null):Bool;

	private var bands:Array<Array<Float>>;
	private var levels:Array<Float>;
	private var pulses:Array<Float>;

	private function new(frameRate:Float, duration:Float, usesDecodedPcm:Bool, bands:Array<Array<Float>>, levels:Array<Float>, pulses:Array<Float>)
	{
		this.frameRate = frameRate;
		this.duration = duration;
		this.usesDecodedPcm = usesDecodedPcm;
		this.bands = bands != null ? bands : [];
		this.levels = levels != null ? levels : [];
		this.pulses = pulses != null ? pulses : [];
		this.bandCount = this.bands.length > 0 ? this.bands[0].length : DEFAULT_BAND_COUNT;
	}

	public static function create(sound:Sound, frameRate:Float = DEFAULT_FRAME_RATE, bandCount:Int = DEFAULT_BAND_COUNT):ShowcaseAudioTrackAnalysis
	{
		var resolvedFrameRate = frameRate > 0.0 ? frameRate : DEFAULT_FRAME_RATE;
		var resolvedBandCount = bandCount > 0 ? bandCount : DEFAULT_BAND_COUNT;
		var buffer = resolveBuffer(sound);
		var fallbackDuration = resolveDuration(sound, buffer);

		if (buffer == null || buffer.data == null || buffer.data.length == 0 || buffer.channels <= 0 || buffer.sampleRate <= 0 || buffer.bitsPerSample <= 0)
		{
			return createSilent(resolvedFrameRate, fallbackDuration, resolvedBandCount, false);
		}

		var totalSamples = resolveSampleCount(buffer);
		if (totalSamples <= 0)
		{
			return createSilent(resolvedFrameRate, fallbackDuration, resolvedBandCount, false);
		}

		var duration = totalSamples / buffer.sampleRate;
		var frameCount = Std.int(Math.ceil(duration * resolvedFrameRate)) + 1;
		if (frameCount <= 0) frameCount = 1;

		var fftSize = DEFAULT_FFT_SIZE;
		while (fftSize > totalSamples && fftSize > 512)
		{
			fftSize >>= 1;
		}
		if (fftSize < 512) fftSize = 512;

		var spectrumBinCount = fftSize >> 1;
		var fft = new ShowcaseFFT(fftSize);
		var real:Array<Float> = [for (_ in 0...fftSize) 0.0];
		var imag:Array<Float> = [for (_ in 0...fftSize) 0.0];
		var window = buildHannWindow(fftSize);
		var bandStarts:Array<Int> = [];
		var bandEnds:Array<Int> = [];
		buildLogBandRanges(buffer.sampleRate, fftSize, resolvedBandCount, bandStarts, bandEnds);

		var rawBands:Array<Array<Float>> = [];
		var rawLevels:Array<Float> = [];
		var rawFlux:Array<Float> = [];
		var previousFrameBands:Array<Float> = [for (_ in 0...resolvedBandCount) 0.0];
		var bandWeights:Array<Float> = [];
		var weightSum = 0.0;

		for (band in 0...resolvedBandCount)
		{
			var t = resolvedBandCount <= 1 ? 0.0 : band / (resolvedBandCount - 1.0);
			var weight = 1.15 - t * 0.35;
			bandWeights.push(weight);
			weightSum += weight;
		}

		var halfWindow = Std.int(fftSize * 0.5);
		for (frame in 0...frameCount)
		{
			var centerSample = Std.int((frame / resolvedFrameRate) * buffer.sampleRate);
			var windowStart = centerSample - halfWindow;

			for (i in 0...fftSize)
			{
				var sampleIndex = windowStart + i;
				var sample = sampleIndex >= 0 && sampleIndex < totalSamples ? readMonoSample(buffer, sampleIndex) : 0.0;
				real[i] = sample * window[i];
				imag[i] = 0.0;
			}

			fft.forward(real, imag);

			var frameBands:Array<Float> = [];
			var level = 0.0;
			var flux = 0.0;

			for (band in 0...resolvedBandCount)
			{
				var startBin = clampInt(bandStarts[band], 1, spectrumBinCount - 1);
				var endBin = clampInt(bandEnds[band], startBin + 1, spectrumBinCount);
				var sum = 0.0;
				var peak = 0.0;
				var sampleCount = 0;

				for (bin in startBin...endBin)
				{
					var magnitude = Math.sqrt(real[bin] * real[bin] + imag[bin] * imag[bin]);
					sum += magnitude;
					if (magnitude > peak) peak = magnitude;
					sampleCount++;
				}

				var averaged = sampleCount > 0 ? sum / sampleCount : 0.0;
				var value = averaged * 0.82 + peak * 0.18;
				frameBands.push(value);
				level += value * bandWeights[band];
				flux += Math.max(0.0, value - previousFrameBands[band]) * bandWeights[band];
				previousFrameBands[band] = value;
			}

			rawBands.push(frameBands);
			rawLevels.push(weightSum > 0.0 ? level / weightSum : 0.0);
			rawFlux.push(weightSum > 0.0 ? flux / weightSum : 0.0);
		}

		var bandPeaks:Array<Float> = [for (_ in 0...resolvedBandCount) 0.0];
		var bandAverages:Array<Float> = [for (_ in 0...resolvedBandCount) 0.0];
		var levelPeak = 0.0;
		var levelAverage = 0.0;
		var fluxPeak = 0.0;
		var fluxAverage = 0.0;

		for (frame in 0...frameCount)
		{
			levelPeak = Math.max(levelPeak, rawLevels[frame]);
			levelAverage += rawLevels[frame];
			fluxPeak = Math.max(fluxPeak, rawFlux[frame]);
			fluxAverage += rawFlux[frame];
			for (band in 0...resolvedBandCount)
			{
				var value = rawBands[frame][band];
				bandPeaks[band] = Math.max(bandPeaks[band], value);
				bandAverages[band] += value;
			}
		}

		if (frameCount > 0)
		{
			levelAverage /= frameCount;
			fluxAverage /= frameCount;
			for (band in 0...resolvedBandCount)
			{
				bandAverages[band] /= frameCount;
			}
		}

		var normalizedBands:Array<Array<Float>> = [];
		var normalizedLevels:Array<Float> = [];
		var normalizedPulses:Array<Float> = [];
		var previousSmoothedBands:Array<Float> = [for (_ in 0...resolvedBandCount) 0.0];
		var previousLevel = 0.0;
		var previousBass = 0.0;
		var fluxReference = Math.max(fluxAverage * 3.2, fluxPeak * 0.55);
		var levelReference = Math.max(levelAverage * 2.5, levelPeak * 0.64);

		for (frame in 0...frameCount)
		{
			var smoothedFrame:Array<Float> = [];
			var weightedLevel = 0.0;
			var bassSum = 0.0;
			var bassCount = 0;

			for (band in 0...resolvedBandCount)
			{
				var t = resolvedBandCount <= 1 ? 0.0 : band / (resolvedBandCount - 1.0);
				var bandReference = Math.max(bandPeaks[band] * 0.92, bandAverages[band] * (1.50 - t * 0.12));
				var normalized = clamp(bandReference > EPSILON ? rawBands[frame][band] / bandReference : 0.0, 0.0, 1.0);
				normalized = Math.pow(clamp(normalized, 0.0, 1.0), 0.92 + t * 0.08);
				if (normalized < 0.008 + t * 0.004) normalized = 0.0;

				var previous = previousSmoothedBands[band];
				var smoothed = normalized > previous
					? previous + (normalized - previous) * (0.72 - t * 0.08)
					: previous + (normalized - previous) * (0.24 - t * 0.05);
				if (smoothed < 0.006) smoothed = 0.0;
				previousSmoothedBands[band] = smoothed;
				smoothedFrame.push(smoothed);
				weightedLevel += smoothed * bandWeights[band];

				if (band < Std.int(Math.ceil(resolvedBandCount * 0.25)))
				{
					bassSum += smoothed;
					bassCount++;
				}
			}

			var frameLevel = weightSum > 0.0 ? weightedLevel / weightSum : 0.0;
			var weightedRawLevel = clamp(levelReference > EPSILON ? rawLevels[frame] / levelReference : 0.0, 0.0, 1.0);
			var level = clamp(frameLevel * 0.84 + Math.pow(weightedRawLevel, 0.96) * 0.16, 0.0, 1.0);
			var bass = bassCount > 0 ? bassSum / bassCount : level;
			var fluxNorm = clamp(fluxReference > EPSILON ? rawFlux[frame] / fluxReference : 0.0, 0.0, 1.0);
			var pulse = clamp(
				fluxNorm * 0.54
				+ Math.max(0.0, bass - previousBass * 0.90) * 0.56
				+ Math.max(0.0, level - previousLevel * 0.92) * 0.24,
				0.0,
				1.0
			);
			if (level < 0.018) level = 0.0;
			if (pulse < 0.018) pulse = 0.0;

			previousBass = bass;
			previousLevel = Math.max(level, previousLevel * 0.84);

			normalizedBands.push(smoothedFrame);
			normalizedLevels.push(level);
			normalizedPulses.push(pulse);
		}

		return new ShowcaseAudioTrackAnalysis(resolvedFrameRate, duration, true, normalizedBands, normalizedLevels, normalizedPulses);
	}

	public static function beginBuild(sound:Sound, frameRate:Float = DEFAULT_FRAME_RATE, bandCount:Int = DEFAULT_BAND_COUNT):ShowcaseAudioTrackAnalysisBuildJob
	{
		return ShowcaseAudioTrackAnalysisBuildJob.create(sound, frameRate, bandCount);
	}

	public function sampleBands(time:Float, out:Array<Float>):Void
	{
		var target = out != null ? out : [];
		var first = resolveFrameValue(bands, resolveFrameIndex(time), 0);
		if (target.length != bandCount)
		{
			target.resize(bandCount);
		}

		for (band in 0...bandCount)
		{
			target[band] = interpolateFrameValue(bands, time, band, first);
		}
	}

	public function sampleLevel(time:Float):Float
	{
		return interpolateScalar(levels, time);
	}

	public function samplePulse(time:Float):Float
	{
		return interpolateScalar(pulses, time);
	}

	private function resolveFrameIndex(time:Float):Float
	{
		if (duration <= 0.0 || frameRate <= 0.0) return 0.0;
		var wrapped = time;
		while (wrapped < 0.0) wrapped += duration;
		while (wrapped >= duration) wrapped -= duration;
		return wrapped * frameRate;
	}

	private function interpolateScalar(values:Array<Float>, time:Float):Float
	{
		if (values == null || values.length == 0) return 0.0;
		var frame = resolveFrameIndex(time);
		var index0 = Std.int(frame);
		var index1 = index0 + 1 < values.length ? index0 + 1 : index0;
		var mix = frame - index0;
		return values[index0] + (values[index1] - values[index0]) * mix;
	}

	private function interpolateFrameValue(values:Array<Array<Float>>, time:Float, band:Int, fallback:Float):Float
	{
		if (values == null || values.length == 0) return fallback;
		var frame = resolveFrameIndex(time);
		var index0 = Std.int(frame);
		var index1 = index0 + 1 < values.length ? index0 + 1 : index0;
		var mix = frame - index0;
		var value0 = values[index0] != null && band < values[index0].length ? values[index0][band] : fallback;
		var value1 = values[index1] != null && band < values[index1].length ? values[index1][band] : value0;
		return value0 + (value1 - value0) * mix;
	}

	private static function resolveFrameValue(values:Array<Array<Float>>, frame:Float, band:Int):Float
	{
		if (values == null || values.length == 0) return 0.0;
		var index = Std.int(frame);
		if (index < 0) index = 0;
		if (index >= values.length) index = values.length - 1;
		return values[index] != null && band < values[index].length ? values[index][band] : 0.0;
	}

	private static function createSilent(frameRate:Float, duration:Float, bandCount:Int, usesDecodedPcm:Bool):ShowcaseAudioTrackAnalysis
	{
		var frames = [[for (_ in 0...bandCount) 0.0]];
		return new ShowcaseAudioTrackAnalysis(frameRate, duration, usesDecodedPcm, frames, [0.0], [0.0]);
	}

	private static function resolveBuffer(sound:Sound):AudioBuffer
	{
		if (sound == null || sound.__data == null) return null;
		return cast sound.__data.nativeData;
	}

	private static function resolveDuration(sound:Sound, buffer:AudioBuffer):Float
	{
		if (buffer != null)
		{
			var totalSamples = resolveSampleCount(buffer);
			if (totalSamples > 0 && buffer.sampleRate > 0)
			{
				return totalSamples / buffer.sampleRate;
			}
		}

		if (sound == null) return 0.0;
		return normalizeSoundLength(sound.length);
	}

	private static function resolveSampleCount(buffer:AudioBuffer):Int
	{
		if (buffer == null || buffer.data == null || buffer.channels <= 0 || buffer.bitsPerSample <= 0) return 0;
		return Std.int((buffer.data.length * 8.0) / (buffer.channels * buffer.bitsPerSample));
	}

	private static function buildHannWindow(size:Int):Array<Float>
	{
		if (size <= 1) return [1.0];
		var result:Array<Float> = [];
		for (index in 0...size)
		{
			result.push(0.5 - 0.5 * Math.cos((Math.PI * 2.0 * index) / (size - 1.0)));
		}
		return result;
	}

	private static function buildLogBandRanges(sampleRate:Int, fftSize:Int, bandCount:Int, starts:Array<Int>, ends:Array<Int>):Void
	{
		var half = fftSize >> 1;
		var maxFrequency = Math.min(sampleRate * 0.5 * 0.94, MAX_FREQUENCY);
		var minFrequency = Math.min(MIN_FREQUENCY, maxFrequency * 0.5);
		var minLog = Math.log(Math.max(1.0, minFrequency));
		var maxLog = Math.log(Math.max(minFrequency + 1.0, maxFrequency));
		var previousEnd = 1;

		for (band in 0...bandCount)
		{
			var t0 = band / bandCount;
			var t1 = (band + 1.0) / bandCount;
			var startFrequency = Math.exp(minLog + (maxLog - minLog) * t0);
			var endFrequency = Math.exp(minLog + (maxLog - minLog) * t1);
			var startBin = clampInt(Std.int(Math.floor(startFrequency * fftSize / sampleRate)), 1, half - 1);
			var endBin = clampInt(Std.int(Math.ceil(endFrequency * fftSize / sampleRate)), startBin + 1, half);
			if (band > 0 && startBin < previousEnd) startBin = previousEnd;
			if (endBin <= startBin) endBin = clampInt(startBin + 1, startBin + 1, half);
			starts.push(startBin);
			ends.push(endBin);
			previousEnd = endBin;
		}

		if (starts.length > 0)
		{
			starts[0] = 1;
			ends[ends.length - 1] = half;
			for (band in 1...bandCount)
			{
				if (starts[band] < ends[band - 1]) starts[band] = ends[band - 1];
				if (ends[band] <= starts[band]) ends[band] = clampInt(starts[band] + 1, starts[band] + 1, half);
			}
		}
	}

	private static function readMonoSample(buffer:AudioBuffer, sampleIndex:Int):Float
	{
		var channels = buffer.channels > 0 ? buffer.channels : 1;
		var bitsPerSample = buffer.bitsPerSample;
		var bytesPerChannel = Std.int(bitsPerSample / 8);
		if (bytesPerChannel <= 0) return 0.0;
		var bytesPerFrame = bytesPerChannel * channels;
		var frameOffset = sampleIndex * bytesPerFrame;
		var sum = 0.0;

		for (channel in 0...channels)
		{
			var offset = frameOffset + channel * bytesPerChannel;
			sum += readChannelSample(buffer, offset, bitsPerSample);
		}

		return channels > 1 ? sum / channels : sum;
	}

	private static function readChannelSample(buffer:AudioBuffer, offset:Int, bitsPerSample:Int):Float
	{
		var data = buffer.data;
		return switch (bitsPerSample)
		{
			case 8:
				(clampByte(data[offset]) - 128.0) / 128.0;
			case 16:
				var lo = clampByte(data[offset]);
				var hi = clampByte(data[offset + 1]);
				var sample = (hi << 8) | lo;
				if (sample > 32767) sample -= 65536;
				sample / 32768.0;
			case 24:
				var b0 = clampByte(data[offset]);
				var b1 = clampByte(data[offset + 1]);
				var b2 = clampByte(data[offset + 2]);
				var sample = (b2 << 16) | (b1 << 8) | b0;
				if ((sample & 0x800000) != 0) sample -= 0x1000000;
				sample / 8388608.0;
			case 32:
				var c0 = clampByte(data[offset]);
				var c1 = clampByte(data[offset + 1]);
				var c2 = clampByte(data[offset + 2]);
				var c3 = clampByte(data[offset + 3]);
				var sample = (c3 << 24) | (c2 << 16) | (c1 << 8) | c0;
				sample / 2147483648.0;
			default:
				0.0;
		}
	}

	private static inline function normalizeSoundLength(value:Float):Float
	{
		return value > 600.0 ? value / 1000.0 : value;
	}

	private static inline function clamp(value:Float, min:Float, max:Float):Float
	{
		return value < min ? min : (value > max ? max : value);
	}

	private static inline function clampInt(value:Int, min:Int, max:Int):Int
	{
		return value < min ? min : (value > max ? max : value);
	}

	private static inline function clampByte(value:Int):Int
	{
		return value < 0 ? 0 : (value > 255 ? 255 : value);
	}
}

@:access(showcase.audio.ShowcaseAudioTrackAnalysis)
class ShowcaseAudioTrackAnalysisBuildJob
{
	private static inline final STAGE_RAW:Int = 0;
	private static inline final STAGE_AGGREGATE:Int = 1;
	private static inline final STAGE_NORMALIZE:Int = 2;
	private static inline final STAGE_COMPLETE:Int = 3;

	public var analysis(default, null):ShowcaseAudioTrackAnalysis;
	public var bandCount(default, null):Int;
	public var duration(default, null):Float;
	public var frameRate(default, null):Float;
	public var isComplete(default, null):Bool;
	public var progress(get, never):Float;
	public var stageLabel(get, never):String;
	public var usesDecodedPcm(default, null):Bool;

	private var buffer:AudioBuffer;
	private var totalSamples:Int;
	private var fftSize:Int;
	private var spectrumBinCount:Int;
	private var fft:ShowcaseFFT;
	private var real:Array<Float>;
	private var imag:Array<Float>;
	private var window:Array<Float>;
	private var bandStarts:Array<Int>;
	private var bandEnds:Array<Int>;
	private var bandWeights:Array<Float>;
	private var weightSum:Float;
	private var frameCount:Int;
	private var stage:Int;
	private var stageFrame:Int;
	private var completedUnits:Int;
	private var totalUnits:Int;
	private var rawBands:Array<Array<Float>>;
	private var rawLevels:Array<Float>;
	private var rawFlux:Array<Float>;
	private var normalizedBands:Array<Array<Float>>;
	private var normalizedLevels:Array<Float>;
	private var normalizedPulses:Array<Float>;
	private var previousFrameBands:Array<Float>;
	private var previousSmoothedBands:Array<Float>;
	private var bandPeaks:Array<Float>;
	private var bandAverageSums:Array<Float>;
	private var bandAverages:Array<Float>;
	private var levelPeak:Float;
	private var levelAverage:Float;
	private var fluxPeak:Float;
	private var fluxAverage:Float;
	private var previousLevel:Float;
	private var previousBass:Float;
	private var levelReference:Float;
	private var fluxReference:Float;

	private function new() {}

	public static function create(sound:Sound, frameRate:Float = 60.0, bandCount:Int = 16):ShowcaseAudioTrackAnalysisBuildJob
	{
		var resolvedFrameRate = frameRate > 0.0 ? frameRate : 60.0;
		var resolvedBandCount = bandCount > 0 ? bandCount : 16;
		var buffer = ShowcaseAudioTrackAnalysis.resolveBuffer(sound);
		var fallbackDuration = ShowcaseAudioTrackAnalysis.resolveDuration(sound, buffer);
		var job = new ShowcaseAudioTrackAnalysisBuildJob();
		job.frameRate = resolvedFrameRate;
		job.bandCount = resolvedBandCount;
		job.duration = fallbackDuration;
		job.stage = STAGE_COMPLETE;
		job.isComplete = false;
		job.usesDecodedPcm = false;

		if (buffer == null || buffer.data == null || buffer.data.length == 0 || buffer.channels <= 0 || buffer.sampleRate <= 0 || buffer.bitsPerSample <= 0)
		{
			job.analysis = ShowcaseAudioTrackAnalysis.createSilent(resolvedFrameRate, fallbackDuration, resolvedBandCount, false);
			job.bandCount = job.analysis.bandCount;
			job.duration = job.analysis.duration;
			job.isComplete = true;
			return job;
		}

		var totalSamples = ShowcaseAudioTrackAnalysis.resolveSampleCount(buffer);
		if (totalSamples <= 0)
		{
			job.analysis = ShowcaseAudioTrackAnalysis.createSilent(resolvedFrameRate, fallbackDuration, resolvedBandCount, false);
			job.bandCount = job.analysis.bandCount;
			job.duration = job.analysis.duration;
			job.isComplete = true;
			return job;
		}

		var duration = totalSamples / buffer.sampleRate;
		var frameCount = Std.int(Math.ceil(duration * resolvedFrameRate)) + 1;
		if (frameCount <= 0) frameCount = 1;

		var fftSize = 1024;
		while (fftSize > totalSamples && fftSize > 512)
		{
			fftSize >>= 1;
		}
		if (fftSize < 512) fftSize = 512;

		var spectrumBinCount = fftSize >> 1;
		var fft = new ShowcaseFFT(fftSize);
		var real:Array<Float> = [for (_ in 0...fftSize) 0.0];
		var imag:Array<Float> = [for (_ in 0...fftSize) 0.0];
		var window = ShowcaseAudioTrackAnalysis.buildHannWindow(fftSize);
		var bandStarts:Array<Int> = [];
		var bandEnds:Array<Int> = [];
		ShowcaseAudioTrackAnalysis.buildLogBandRanges(buffer.sampleRate, fftSize, resolvedBandCount, bandStarts, bandEnds);

		var bandWeights:Array<Float> = [];
		var weightSum = 0.0;
		for (band in 0...resolvedBandCount)
		{
			var t = resolvedBandCount <= 1 ? 0.0 : band / (resolvedBandCount - 1.0);
			var weight = 1.15 - t * 0.35;
			bandWeights.push(weight);
			weightSum += weight;
		}

		job.buffer = buffer;
		job.totalSamples = totalSamples;
		job.fftSize = fftSize;
		job.spectrumBinCount = spectrumBinCount;
		job.fft = fft;
		job.real = real;
		job.imag = imag;
		job.window = window;
		job.bandStarts = bandStarts;
		job.bandEnds = bandEnds;
		job.bandWeights = bandWeights;
		job.weightSum = weightSum;
		job.duration = duration;
		job.frameCount = frameCount;
		job.totalUnits = frameCount * 3;
		job.stage = STAGE_RAW;
		job.stageFrame = 0;
		job.rawBands = [];
		job.rawLevels = [];
		job.rawFlux = [];
		job.normalizedBands = [];
		job.normalizedLevels = [];
		job.normalizedPulses = [];
		job.previousFrameBands = [for (_ in 0...resolvedBandCount) 0.0];
		job.previousSmoothedBands = [for (_ in 0...resolvedBandCount) 0.0];
		job.bandPeaks = [for (_ in 0...resolvedBandCount) 0.0];
		job.bandAverageSums = [for (_ in 0...resolvedBandCount) 0.0];
		job.bandAverages = [for (_ in 0...resolvedBandCount) 0.0];
		job.levelPeak = 0.0;
		job.levelAverage = 0.0;
		job.fluxPeak = 0.0;
		job.fluxAverage = 0.0;
		job.previousLevel = 0.0;
		job.previousBass = 0.0;
		job.levelReference = 0.0;
		job.fluxReference = 0.0;
		job.usesDecodedPcm = true;
		return job;
	}

	public function update(maxMilliseconds:Float = 1.5, minUnits:Int = 1):Int
	{
		if (isComplete) return 0;

		var deadline = haxe.Timer.stamp() + Math.max(0.0, maxMilliseconds) / 1000.0;
		var minimumUnits = minUnits < 0 ? 0 : minUnits;
		var processed = 0;

		while (!isComplete)
		{
			if (processed >= minimumUnits && haxe.Timer.stamp() >= deadline) break;
			processNextUnit();
			processed++;
		}

		return processed;
	}

	private function processNextUnit():Void
	{
		switch (stage)
		{
			case STAGE_RAW:
				processRawFrame(stageFrame);
				stageFrame++;
				completedUnits++;
				if (stageFrame >= frameCount)
				{
					stage = STAGE_AGGREGATE;
					stageFrame = 0;
				}
			case STAGE_AGGREGATE:
				processAggregateFrame(stageFrame);
				stageFrame++;
				completedUnits++;
				if (stageFrame >= frameCount)
				{
					finalizeAggregateStage();
					stage = STAGE_NORMALIZE;
					stageFrame = 0;
				}
			case STAGE_NORMALIZE:
				processNormalizeFrame(stageFrame);
				stageFrame++;
				completedUnits++;
				if (stageFrame >= frameCount)
				{
					finishAnalysis();
				}
			default:
				isComplete = true;
		}
	}

	private function processRawFrame(frame:Int):Void
	{
		var halfWindow = Std.int(fftSize * 0.5);
		var centerSample = Std.int((frame / frameRate) * buffer.sampleRate);
		var windowStart = centerSample - halfWindow;

		for (i in 0...fftSize)
		{
			var sampleIndex = windowStart + i;
			var sample = sampleIndex >= 0 && sampleIndex < totalSamples ? ShowcaseAudioTrackAnalysis.readMonoSample(buffer, sampleIndex) : 0.0;
			real[i] = sample * window[i];
			imag[i] = 0.0;
		}

		fft.forward(real, imag);

		var frameBands:Array<Float> = [];
		var level = 0.0;
		var flux = 0.0;

		for (band in 0...bandCount)
		{
			var startBin = ShowcaseAudioTrackAnalysis.clampInt(bandStarts[band], 1, spectrumBinCount - 1);
			var endBin = ShowcaseAudioTrackAnalysis.clampInt(bandEnds[band], startBin + 1, spectrumBinCount);
			var sum = 0.0;
			var peak = 0.0;
			var sampleCount = 0;

			for (bin in startBin...endBin)
			{
				var magnitude = Math.sqrt(real[bin] * real[bin] + imag[bin] * imag[bin]);
				sum += magnitude;
				if (magnitude > peak) peak = magnitude;
				sampleCount++;
			}

			var averaged = sampleCount > 0 ? sum / sampleCount : 0.0;
			var value = averaged * 0.82 + peak * 0.18;
			frameBands.push(value);
			level += value * bandWeights[band];
			flux += Math.max(0.0, value - previousFrameBands[band]) * bandWeights[band];
			previousFrameBands[band] = value;
		}

		rawBands.push(frameBands);
		rawLevels.push(weightSum > 0.0 ? level / weightSum : 0.0);
		rawFlux.push(weightSum > 0.0 ? flux / weightSum : 0.0);
	}

	private function processAggregateFrame(frame:Int):Void
	{
		var frameLevel = rawLevels[frame];
		var frameFlux = rawFlux[frame];
		levelPeak = Math.max(levelPeak, frameLevel);
		levelAverage += frameLevel;
		fluxPeak = Math.max(fluxPeak, frameFlux);
		fluxAverage += frameFlux;

		for (band in 0...bandCount)
		{
			var value = rawBands[frame][band];
			bandPeaks[band] = Math.max(bandPeaks[band], value);
			bandAverageSums[band] += value;
		}
	}

	private function finalizeAggregateStage():Void
	{
		if (frameCount > 0)
		{
			levelAverage /= frameCount;
			fluxAverage /= frameCount;
			for (band in 0...bandCount)
			{
				bandAverages[band] = bandAverageSums[band] / frameCount;
			}
		}

		fluxReference = Math.max(fluxAverage * 3.2, fluxPeak * 0.55);
		levelReference = Math.max(levelAverage * 2.5, levelPeak * 0.64);
	}

	private function processNormalizeFrame(frame:Int):Void
	{
		var smoothedFrame:Array<Float> = [];
		var weightedLevel = 0.0;
		var bassSum = 0.0;
		var bassCount = 0;

		for (band in 0...bandCount)
		{
			var t = bandCount <= 1 ? 0.0 : band / (bandCount - 1.0);
			var bandReference = Math.max(bandPeaks[band] * 0.92, bandAverages[band] * (1.50 - t * 0.12));
			var normalized = ShowcaseAudioTrackAnalysis.clamp(
				bandReference > ShowcaseAudioTrackAnalysis.EPSILON ? rawBands[frame][band] / bandReference : 0.0,
				0.0,
				1.0
			);
			normalized = Math.pow(ShowcaseAudioTrackAnalysis.clamp(normalized, 0.0, 1.0), 0.92 + t * 0.08);
			if (normalized < 0.008 + t * 0.004) normalized = 0.0;

			var previous = previousSmoothedBands[band];
			var smoothed = normalized > previous
				? previous + (normalized - previous) * (0.72 - t * 0.08)
				: previous + (normalized - previous) * (0.24 - t * 0.05);
			if (smoothed < 0.006) smoothed = 0.0;
			previousSmoothedBands[band] = smoothed;
			smoothedFrame.push(smoothed);
			weightedLevel += smoothed * bandWeights[band];

			if (band < Std.int(Math.ceil(bandCount * 0.25)))
			{
				bassSum += smoothed;
				bassCount++;
			}
		}

		var frameLevel = weightSum > 0.0 ? weightedLevel / weightSum : 0.0;
		var weightedRawLevel = ShowcaseAudioTrackAnalysis.clamp(
			levelReference > ShowcaseAudioTrackAnalysis.EPSILON ? rawLevels[frame] / levelReference : 0.0,
			0.0,
			1.0
		);
		var level = ShowcaseAudioTrackAnalysis.clamp(frameLevel * 0.84 + Math.pow(weightedRawLevel, 0.96) * 0.16, 0.0, 1.0);
		var bass = bassCount > 0 ? bassSum / bassCount : level;
		var fluxNorm = ShowcaseAudioTrackAnalysis.clamp(
			fluxReference > ShowcaseAudioTrackAnalysis.EPSILON ? rawFlux[frame] / fluxReference : 0.0,
			0.0,
			1.0
		);
		var pulse = ShowcaseAudioTrackAnalysis.clamp(
			fluxNorm * 0.54
			+ Math.max(0.0, bass - previousBass * 0.90) * 0.56
			+ Math.max(0.0, level - previousLevel * 0.92) * 0.24,
			0.0,
			1.0
		);
		if (level < 0.018) level = 0.0;
		if (pulse < 0.018) pulse = 0.0;

		previousBass = bass;
		previousLevel = Math.max(level, previousLevel * 0.84);

		normalizedBands.push(smoothedFrame);
		normalizedLevels.push(level);
		normalizedPulses.push(pulse);
	}

	private function finishAnalysis():Void
	{
		var resultBands = normalizedBands;
		var resultLevels = normalizedLevels;
		var resultPulses = normalizedPulses;
		releaseScratchState();
		analysis = new ShowcaseAudioTrackAnalysis(frameRate, duration, usesDecodedPcm, resultBands, resultLevels, resultPulses);
		stage = STAGE_COMPLETE;
		isComplete = true;
	}

	private function releaseScratchState():Void
	{
		buffer = null;
		totalSamples = 0;
		fftSize = 0;
		spectrumBinCount = 0;
		fft = null;
		real = null;
		imag = null;
		window = null;
		bandStarts = null;
		bandEnds = null;
		bandWeights = null;
		rawBands = null;
		rawLevels = null;
		rawFlux = null;
		normalizedBands = null;
		normalizedLevels = null;
		normalizedPulses = null;
		previousFrameBands = null;
		previousSmoothedBands = null;
		bandPeaks = null;
		bandAverageSums = null;
		bandAverages = null;
	}

	private function get_progress():Float
	{
		if (isComplete) return 1.0;
		if (totalUnits <= 0) return 1.0;
		return completedUnits / totalUnits;
	}

	private function get_stageLabel():String
	{
		return switch (stage)
		{
			case STAGE_RAW: "FFT pass";
			case STAGE_AGGREGATE: "Leveling";
			case STAGE_NORMALIZE: "Smoothing";
			default: usesDecodedPcm ? "Ready" : "Fallback";
		};
	}
}

private class ShowcaseFFT
{
	public var size(default, null):Int;

	private var reversed:Array<Int>;

	public function new(size:Int)
	{
		this.size = size;
		this.reversed = buildBitReversal(size);
	}

	public function forward(real:Array<Float>, imag:Array<Float>):Void
	{
		for (index in 0...size)
		{
			var reversedIndex = reversed[index];
			if (reversedIndex <= index) continue;

			var swapReal = real[index];
			real[index] = real[reversedIndex];
			real[reversedIndex] = swapReal;

			var swapImag = imag[index];
			imag[index] = imag[reversedIndex];
			imag[reversedIndex] = swapImag;
		}

		var length = 2;
		while (length <= size)
		{
			var halfLength = length >> 1;
			var angle = -2.0 * Math.PI / length;
			var stepCos = Math.cos(angle);
			var stepSin = Math.sin(angle);
			var start = 0;

			while (start < size)
			{
				var wReal = 1.0;
				var wImag = 0.0;
				for (offset in 0...halfLength)
				{
					var evenIndex = start + offset;
					var oddIndex = evenIndex + halfLength;
					var oddReal = real[oddIndex] * wReal - imag[oddIndex] * wImag;
					var oddImag = real[oddIndex] * wImag + imag[oddIndex] * wReal;
					var evenReal = real[evenIndex];
					var evenImag = imag[evenIndex];

					real[evenIndex] = evenReal + oddReal;
					imag[evenIndex] = evenImag + oddImag;
					real[oddIndex] = evenReal - oddReal;
					imag[oddIndex] = evenImag - oddImag;

					var nextWReal = wReal * stepCos - wImag * stepSin;
					wImag = wReal * stepSin + wImag * stepCos;
					wReal = nextWReal;
				}
				start += length;
			}

			length <<= 1;
		}
	}

	private static function buildBitReversal(size:Int):Array<Int>
	{
		var result:Array<Int> = [];
		var bits = 0;
		var value = size;
		while (value > 1)
		{
			value >>= 1;
			bits++;
		}

		for (index in 0...size)
		{
			var source = index;
			var reversed = 0;
			for (_ in 0...bits)
			{
				reversed = (reversed << 1) | (source & 1);
				source >>= 1;
			}
			result.push(reversed);
		}
		return result;
	}
}
