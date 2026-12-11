import gx._internal.lime.audio.LimeAudioBackend;
import gx.audio.AudioEngine;
import gx.audio.AudioVoice;
import gx.audio.PlaybackOptions;
import gx.audio.Sound;
import haxe.io.Bytes;
import lime._internal.backend.native.NativeAudioSource;
import lime.app.Application;
import lime.media.AudioBuffer;
import lime.media.AudioSource;

/**
	Native streamed-audio validation: real OpenAL, real lime streams, no listening. Each scenario plays in real time while
	lime's test hooks report every buffer it queues and every way it starts a source; the queued bytes are located in a
	full decode of the same file, so a repeated, skipped or misplaced stretch, or a source started twice, fails a check.
**/
class Main extends Application {
	static function main():Void {
		#if !lime_audio_test_hooks
		throw "Compile with -D lime_audio_test_hooks";
		#end
		var output = Sys.getEnv("GRAPHAXE_AUDIO_TEST_OUTPUT");
		if (output == null || !sys.FileSystem.isDirectory(output)) throw "Provide an existing GRAPHAXE_AUDIO_TEST_OUTPUT directory";
		var app = new Main(output);
		app.createWindow({title: "Graphaxe streamed audio validation", width: 360, height: 80, frameRate: 120, resizable: false});
		Sys.exit(app.exec());
	}

	final output:String;
	final runner:Runner;

	public function new(output:String) {
		super();
		this.output = output;
		runner = new Runner(output, Sys.getEnv("GRAPHAXE_AUDIO_TEST_OGG"), Sys.getEnv("GRAPHAXE_AUDIO_TEST_ONLY"));
	}

	override public function update(deltaTime:Int):Void {
		if (runner.step()) {
			var report = runner.report();
			sys.io.File.saveContent(output + "/result.json", haxe.Json.stringify(report, null, "  "));
			Sys.println(runner.summary());
			Sys.exit(report.success ? 0 : 1);
		}
	}
}

/** One queued buffer, placed in the reference decode; `segment` counts the times its source's queue was emptied. **/
private typedef Queued = {source:Int, segment:Int, time:Float, frames:Int, at:Int, matched:Bool};

private class Fixture {
	public final name:String;
	public final path:String;
	public final reference:AudioBuffer;
	public final frameBytes:Int;
	public final frames:Int;
	public final rate:Int;

	public function new(name:String, path:String) {
		this.name = name;
		this.path = path;
		reference = AudioBuffer.fromFile(path);
		if (reference == null || reference.data == null) throw 'Could not decode $path';
		frameBytes = reference.channels * Std.int(reference.bitsPerSample / 8);
		frames = Std.int(reference.data.length / frameBytes);
		rate = reference.sampleRate;
	}

	public var seconds(get, never):Float;

	function get_seconds():Float return frames / rate;

	public inline function sampleAt(frame:Int, channel:Int):Int {
		return sample(frame, channel);
	}

	inline function sample(frame:Int, channel:Int):Int {
		var at = frame * frameBytes + channel * 2;
		var v = reference.data[at] | (reference.data[at + 1] << 8);
		return v >= 32768 ? v - 65536 : v;
	}

	static inline function sampleOf(bytes:Bytes, frame:Int, channel:Int, frameBytes:Int):Int {
		var v = bytes.getUInt16(frame * frameBytes + channel * 2);
		return v >= 32768 ? v - 65536 : v;
	}

	/**
		Where `bytes` sits in the reference, searched within `window` frames of `expected`: the frame whose next samples
		match within `tolerance` (decoders may differ by a rounding step), or -1.
	**/
	public function locate(bytes:Bytes, expected:Int, window:Int, tolerance:Int):Int {
		var probe = Std.int(Math.min(64, bytes.length / frameBytes));
		var best = -1, bestDistance = 0x7FFFFFFF;
		var from = expected - window, to = expected + window;
		if (from < 0) from = 0;
		if (to > frames - probe) to = frames - probe;
		for (f in from...to + 1) {
			var ok = true;
			for (i in 0...probe) {
				for (c in 0...reference.channels) {
					var d = sampleOf(bytes, i, c, frameBytes) - sample(f + i, c);
					if (d > tolerance || d < -tolerance) {
						ok = false;
						break;
					}
				}
				if (!ok) break;
			}
			if (ok) {
				var distance = f > expected ? f - expected : expected - f;
				if (distance < bestDistance) {
					best = f;
					bestDistance = distance;
				}
			}
		}
		return best;
	}

	/** Whether all of `bytes` matches the reference from `frame`, from its `skip`th frame on. **/
	public function matches(bytes:Bytes, frame:Int, tolerance:Int, skip:Int = 0):Bool {
		var count = Std.int(bytes.length / frameBytes);
		if (frame + count > frames) return false;
		for (i in skip...count) for (c in 0...reference.channels) {
			var d = sampleOf(bytes, i, c, frameBytes) - sample(frame + i, c);
			if (d > tolerance || d < -tolerance) return false;
		}
		return true;
	}

	/** A WAV whose frames say where they are: frame n's left sample is n's low 15 bits, its right one the next 15. **/
	public static function writeCounting(path:String, seconds:Float, rate:Int = 44100):Void {
		var frames = Std.int(seconds * rate);
		var data = Bytes.alloc(frames * 4);
		for (f in 0...frames) {
			data.setUInt16(f * 4, f & 0x7FFF);
			data.setUInt16(f * 4 + 2, (f >> 15) & 0x7FFF);
		}
		var out = new haxe.io.BytesOutput();
		out.writeString("RIFF");
		out.writeInt32(36 + data.length);
		out.writeString("WAVEfmt ");
		out.writeInt32(16);
		out.writeUInt16(1);
		out.writeUInt16(2);
		out.writeInt32(rate);
		out.writeInt32(rate * 4);
		out.writeUInt16(4);
		out.writeUInt16(16);
		out.writeString("data");
		out.writeInt32(data.length);
		out.write(data);
		sys.io.File.saveBytes(path, out.getBytes());
	}
}

private class Check {
	public final name:String;
	public final ok:Bool;
	public final detail:String;

	public function new(name:String, ok:Bool, detail:String) {
		this.name = name;
		this.ok = ok;
		this.detail = detail;
	}
}

/** What happened to the sources of one scenario: queued buffers, starts, completions and the times they reported. **/
private class Recording {
	public final queued:Array<Queued> = [];
	public final starts:Array<{source:Int, how:String, segment:Int}> = [];
	public final sources:Array<AudioSource> = [];
	/** The segment each source is queuing now. **/
	public final segments:Array<Int> = [];
	var nextSegment = 0;
	public var marks:Map<String, Int> = new Map();
	public var startMarks:Map<String, Int> = new Map();

	public function new() {}

	public function id(source:AudioSource):Int {
		var i = sources.indexOf(source);
		if (i < 0) {
			sources.push(source);
			segments.push(-1);
			i = sources.length - 1;
		}
		return i;
	}

	public function queue(source:AudioSource, emptied:Bool):{id:Int, segment:Int} {
		var i = id(source);
		if (emptied || segments[i] < 0) segments[i] = nextSegment++;
		return {id: i, segment: segments[i]};
	}

	public function start(source:AudioSource, how:String):Void {
		var i = id(source);
		starts.push({source: i, how: how, segment: segments[i]});
	}

	/** Buffers OpenAL was asked to play: those of segments a start began, not a stop's rewind or a seek before playing. **/
	public function played(list:Array<Queued>):Array<Queued> {
		var started = new Map<Int, Bool>();
		for (s in starts) started.set(s.segment, true);
		return [for (q in list) if (started.exists(q.segment)) q];
	}

	/** Remembers where the record stands, so checks can look at what came after `name`. **/
	public function mark(name:String):Void {
		marks.set(name, queued.length);
		startMarks.set(name, starts.length);
	}

	public function queuedSince(name:String, ?source:Int):Array<Queued> {
		var from = marks.exists(name) ? marks.get(name) : 0;
		return [for (i in from...queued.length) if (source == null || queued[i].source == source) queued[i]];
	}

	public function startsSince(name:String, ?source:Int):Array<String> {
		var from = startMarks.exists(name) ? startMarks.get(name) : 0;
		return [for (i in from...starts.length) if (source == null || starts[i].source == source) starts[i].how];
	}
}

private class Scenario {
	public final name:String;
	public final fixture:Fixture;
	public final checks:Array<Check> = [];
	public final record = new Recording();
	public var steps:Array<Void->Bool> = [];
	public var finish:Void->Void;
	public var started = 0.0;
	public var timeout = 30.0;
	/** The first time OpenAL held a different number of buffers for a source than lime thought it had queued. **/
	public var queueMismatch:String = null;

	public function new(name:String, fixture:Fixture) {
		this.name = name;
		this.fixture = fixture;
	}

	public function check(name:String, ok:Bool, detail:String = ""):Void {
		checks.push(new Check(name, ok, detail));
	}

	public var ok(get, never):Bool;

	function get_ok():Bool {
		for (c in checks) if (!c.ok) return false;
		return checks.length > 0;
	}
}

private class Runner {
	static inline final TOLERANCE_WAV = 0;
	static inline final TOLERANCE_OGG = 4;

	final output:String;
	final scenarios:Array<Scenario> = [];
	var current = -1;
	var stepIndex = 0;
	var waitUntil = 0.0;
	var engine:AudioEngine;

	public function new(output:String, ogg:String, only:String) {
		this.output = output;
		var long = output + "/counting-6s.wav", short = output + "/counting-1500ms.wav";
		Fixture.writeCounting(long, 6);
		Fixture.writeCounting(short, 1.5);
		var fixtures = [new Fixture("wav", long)];
		if (ogg != null && ogg != "") fixtures.push(new Fixture("ogg", ogg));
		var shortWav = new Fixture("wav", short);
		engine = new AudioEngine(new LimeAudioBackend());

		for (f in fixtures) {
			scenarios.push(playThrough(f));
			scenarios.push(seekPlaying(f));
			scenarios.push(pauseResume(f));
			scenarios.push(playTogether(f));
			scenarios.push(resumeTogether(f));
			scenarios.push(stall(f));
			scenarios.push(menuMusic(f));
		}
		// The stream reader for `readFrames` decodes Ogg Vorbis (the counting WAV streams through SDL_sound)
		for (f in fixtures) if (f.name == "ogg") scenarios.push(readStreamed(f));
		scenarios.push(inlineLoops(shortWav));
		scenarios.push(voiceLoop(shortWav, false));
		scenarios.push(voiceLoop(shortWav, true));
		if (only != null && only != "") {
			var keep = only.split(",");
			for (s in scenarios.copy()) if (keep.indexOf(s.name.split(" ")[0]) < 0) scenarios.remove(s);
		}

		// Lime feeds streams from a thread of its own, so the hooks only post what happened; the main thread takes it in
		// order (drainHooks), as a hook can't wait for the main thread while lime holds the source's locks
		NativeAudioSource.onTestQueue = function(source, bytes, time, emptied) hooks.add(() -> onQueue(source, bytes, time, emptied));
		NativeAudioSource.onTestStart = function(source, how) hooks.add(() -> onStart(source, how));
	}

	final hooks = new sys.thread.Deque<Void->Void>();

	function drainHooks():Void {
		var hook = hooks.pop(false);
		while (hook != null) {
			hook();
			hook = hooks.pop(false);
		}
	}

	function onQueue(source:AudioSource, bytes:Bytes, time:Float, emptied:Bool):Void {
		if (current < 0 || current >= scenarios.length) return;
		var s = scenarios[current];
		var f = s.fixture;
		var where = s.record.queue(source, emptied);
		var tolerance = f.name == "ogg" ? TOLERANCE_OGG : TOLERANCE_WAV;
		// Within a segment a buffer belongs straight after the one before (silence matches anywhere, so look there
		// first); the first buffer of a segment, after a seek, is looked for around its stream time
		var previous:Queued = null;
		for (i in 0...s.record.queued.length) {
			var q = s.record.queued[s.record.queued.length - 1 - i];
			if (q.source == where.id) {
				if (q.segment == where.segment && q.matched) previous = q;
				break;
			}
		}
		var at = -1;
		if (previous != null && f.matches(bytes, previous.at + previous.frames, tolerance)) at = previous.at + previous.frames;
		if (at < 0) at = f.locate(bytes, Std.int(time * f.rate), f.name == "ogg" ? 4096 : 64, tolerance);
		// After a seek a decoder may need a few frames to settle; the rest of the buffer must match
		var matched = at >= 0 && f.matches(bytes, at, tolerance, f.name == "ogg" && previous == null ? 2048 : 0);
		s.record.queued.push({source: where.id, segment: where.segment, time: time, frames: Std.int(bytes.length / f.frameBytes), at: at, matched: matched});
	}

	function onStart(source:AudioSource, how:String):Void {
		if (current < 0 || current >= scenarios.length) return;
		var s = scenarios[current];
		s.record.start(source, how);
	}

	/** Advances the scenarios; true when all have run. **/
	public function step():Bool {
		drainHooks();
		var now = haxe.Timer.stamp();
		if (now < waitUntil) return false;
		if (current < 0 || stepIndex >= scenarios[current].steps.length) {
			if (current >= 0 && scenarios[current].finish != null) {
				var done = scenarios[current];
				checkQueues(done);
				done.finish();
				done.check("OpenAL holds the buffers lime queued", done.queueMismatch == null, done.queueMismatch == null ? "" : done.queueMismatch);
			}
			current++;
			stepIndex = 0;
			if (current >= scenarios.length) return true;
			scenarios[current].started = now;
			Sys.println('Running ${scenarios[current].name}');
		}
		var s = scenarios[current];
		checkQueues(s);
		if (now - s.started > s.timeout) {
			s.check("finishes in time", false, 'still at step $stepIndex after ${s.timeout} s');
			stepIndex = s.steps.length;
			return false;
		}
		if (s.steps[stepIndex]()) stepIndex++;
		return false;
	}

	/**
		OpenAL's own count of a stream's queued buffers against lime's: a buffer lime failed to unqueue stays in OpenAL's
		queue, and then the audio lime writes into it never plays (OpenAL keeps the old contents of a queued buffer).
	**/
	@:access(lime.media.AudioSource)
	@:access(lime._internal.backend.native.NativeAudioSource)
	static function checkQueues(s:Scenario):Void {
		if (s.queueMismatch != null) return;
		for (i in 0...s.record.sources.length) {
			var backend = s.record.sources[i].__backend;
			if (backend == null || backend.handle == null || !backend.stream) continue;
			// Under the source's state lock, as lime's feeding thread changes the queue
			#if !lime_audio_no_stream_thread backend.stateMutex.acquire(); #end
			var held = lime.media.openal.AL.getSourcei(backend.handle, lime.media.openal.AL.BUFFERS_QUEUED);
			var counted = backend.queuedBufferCount;
			#if !lime_audio_no_stream_thread backend.stateMutex.release(); #end
			if (held != counted) {
				s.queueMismatch = 'source $i: OpenAL holds $held buffers, lime counts $counted';
				return;
			}
		}
	}

	/**
		The frame of the file that OpenAL plays now, or goes on from if it is paused: where the oldest buffer of its queue
		lies, and how far from there it is. It holds the last buffers that lime reported, whether lime kept them or filled
		them anew. -1 if that isn't known.
	**/
	@:access(lime.media.AudioSource)
	@:access(lime._internal.backend.native.NativeAudioSource)
	function playingFrame(s:Scenario, source:AudioSource):Int {
		var backend = source.__backend;
		// With both locks no buffer is reported and not queued yet
		backend.lockAll();
		var held = lime.media.openal.AL.getSourcei(backend.handle, lime.media.openal.AL.BUFFERS_QUEUED);
		var offset = lime.media.openal.AL.getSourcei(backend.handle, lime.media.openal.AL.SAMPLE_OFFSET);
		drainHooks();
		backend.unlockAll();
		var id = s.record.id(source);
		var buffers = [for (q in s.record.queued) if (q.source == id && q.segment == s.record.segments[id]) q];
		if (held < 1 || held > buffers.length) return -1;
		var oldest = buffers[buffers.length - held];
		return oldest.matched ? oldest.at + offset : -1;
	}

	/**
		It starts neither before nor after where it paused. When it was looked at, `took` seconds after it was started, it may
		have played for that long, which OpenAL counts in steps of up to 20 ms. A stream that is sought to go on starts at a
		whole millisecond.
	**/
	static function checkResumed(s:Scenario, label:String, pausedAt:Int, stopped:Int, resumed:Int, took:Float):Void {
		var rate = s.fixture.rate, expected = Std.int(pausedAt / 1000 * rate), least = stopped - rate / 500, most = stopped + rate * (took + 0.02);
		s.check('${label}paused at the reported time', stopped >= 0 && Math.abs(stopped - expected) <= rate / 100, 'paused at frame $stopped, reported ${expected} (${pausedAt} ms)');
		s.check('${label}resumes where it paused', stopped >= 0 && resumed >= least && resumed <= most,
			'plays at frame $resumed ${Math.round(took * 1000)} ms later, paused at frame $stopped');
	}

	function wait(seconds:Float):Void->Bool {
		var armed = false;
		return function() {
			if (!armed) {
				armed = true;
				waitUntil = haxe.Timer.stamp() + seconds;
				return false;
			}
			return true;
		};
	}

	inline function once(action:Void->Void):Void->Bool {
		return function() {
			action();
			return true;
		};
	}

	/** Samples the reported time once: the largest backward step so far, in ms. **/
	function watchTime(source:Void->AudioSource, into:{maxBack:Float, last:Float, samples:Int, backAt:Float}):Void->Bool {
		return function() {
			var t = source().currentTime;
			if (into.samples > 0 && into.last - t > into.maxBack) {
				into.maxBack = into.last - t;
				into.backAt = into.last;
			}
			into.last = t;
			into.samples++;
			return true;
		};
	}

	/** Plays (or waits) for `seconds`, sampling the reported time each frame. **/
	function playFor(source:Void->AudioSource, seconds:Float, time:{maxBack:Float, last:Float, samples:Int, backAt:Float}):Void->Bool {
		var end = -1.0;
		return function() {
			var now = haxe.Timer.stamp();
			if (end < 0) end = now + seconds;
			var t = source().currentTime;
			if (time.samples > 0 && time.last - t > time.maxBack) {
				time.maxBack = time.last - t;
				time.backAt = time.last;
			}
			time.last = t;
			time.samples++;
			return now >= end;
		};
	}

	static function newTime() return {maxBack: 0.0, last: 0.0, samples: 0, backAt: 0.0};

	/** Every buffer is found in the reference and follows on from the one before it, unless it is a `jumps` start. **/
	static function checkContinuity(s:Scenario, list:Array<Queued>, label:String):Void {
		var unmatched = [for (q in list) if (!q.matched) q];
		s.check('$label: every queued buffer is the file\'s own audio', unmatched.length == 0,
			unmatched.length == 0 ? '${list.length} buffers' : '${unmatched.length} of ${list.length} unmatched, first at stream time ${unmatched[0].time}');
		var breaks = [];
		for (i in 1...list.length) {
			var a = list[i - 1], b = list[i];
			if (a.segment != b.segment || !a.matched || !b.matched) continue;
			if (b.at != a.at + a.frames) breaks.push('${a.at + a.frames} -> ${b.at}');
		}
		s.check('$label: buffers follow on with nothing repeated or skipped', breaks.length == 0, breaks.length == 0 ? "" : breaks.slice(0, 4).join(", "));
	}

	function playThrough(f:Fixture):Scenario {
		var s = new Scenario('play_through (${f.name})', f);
		var source:AudioSource = null, completes = 0, time = newTime();
		s.steps = [
			once(() -> {
				source = new AudioSource(AudioBuffer.fromFileStream(f.path));
				source.gain = 0;
				source.onComplete.add(() -> completes++);
				s.record.id(source);
				source.play();
			}),
			function() {
				watchTime(() -> source, time)();
				return completes > 0;
			},
			wait(0.3)
		];
		s.timeout = f.seconds + 5;
		s.finish = function() {
			var q = s.record.played(s.record.queuedSince(""));
			checkContinuity(s, q, "playback");
			s.check("starts at the beginning", q.length > 0 && q[0].at == 0, q.length > 0 ? 'first buffer at frame ${q[0].at}' : "nothing queued");
			var last = q.length > 0 ? q[q.length - 1] : null;
			// Decoders may disagree on a compressed file's exact length by a few frames
			s.check("reaches the end", last != null && last.at + last.frames >= f.frames - f.rate / 100, last != null ? 'last frame ${last.at + last.frames} of ${f.frames}' : "");
			s.check("started once", s.record.starts.length == 1, Std.string(s.record.starts));
			s.check("completes once", completes == 1, '$completes completions');
			s.check("reported time never steps back", time.maxBack <= 30, 'largest step back ${time.maxBack} ms, from ${time.backAt} ms, over ${time.samples} samples');
			source.dispose();
		};
		return s;
	}

	function seekPlaying(f:Fixture):Scenario {
		var s = new Scenario('seek_playing (${f.name})', f);
		var source:AudioSource = null, time = newTime(), target = Std.int(f.seconds * 1000 / 2);
		var after = newTime();
		s.steps = [
			once(() -> {
				source = new AudioSource(AudioBuffer.fromFileStream(f.path));
				source.gain = 0;
				s.record.id(source);
				source.play();
			}),
			playFor(() -> source, 0.6, time),
			once(() -> {
				s.record.mark("seek");
				source.currentTime = target;
			}),
			function() {
				after.last = target;
				after.samples = 1;
				return true;
			},
			playFor(() -> source, 1.0, after)
		];
		s.finish = function() {
			var q = s.record.played(s.record.queuedSince("seek"));
			var expected = Std.int(target / 1000 * f.rate);
			checkContinuity(s, q, "after the seek");
			s.check("continues from the seek target", q.length > 0 && Math.abs(q[0].at - expected) <= f.rate / 100,
				q.length > 0 ? 'first buffer at frame ${q[0].at}, target ${expected}' : "nothing queued");
			var starts = s.record.startsSince("seek");
			s.check("the seek starts the source once", starts.length == 1 && starts[0] == "play", Std.string(starts));
			s.check("reported time after the seek never steps back", after.maxBack <= 30, 'largest step back ${after.maxBack} ms, from ${after.backAt} ms');
			source.dispose();
		};
		return s;
	}

	function pauseResume(f:Fixture):Scenario {
		var s = new Scenario('pause_resume (${f.name})', f);
		var source:AudioSource = null, before = newTime(), after = newTime(), pausedAt = 0, stopped = -1, resumed = -1, took = 0.0;
		s.steps = [
			once(() -> {
				source = new AudioSource(AudioBuffer.fromFileStream(f.path));
				source.gain = 0;
				s.record.id(source);
				source.play();
			}),
			playFor(() -> source, 1.1, before),
			once(() -> {
				source.pause();
				pausedAt = source.currentTime;
			}),
			wait(0.4),
			once(() -> {
				stopped = playingFrame(s, source);
				s.record.mark("resume");
				took = -haxe.Timer.stamp();
				source.play();
				resumed = playingFrame(s, source);
				took += haxe.Timer.stamp();
				after.last = pausedAt;
				after.samples = 1;
			}),
			playFor(() -> source, 1.0, after)
		];
		s.finish = function() {
			checkContinuity(s, s.record.played(s.record.queuedSince("")), "across the pause");
			s.check("the stream goes on after resuming", s.record.queuedSince("resume").length > 0);
			checkResumed(s, "", pausedAt, stopped, resumed, took);
			var starts = s.record.startsSince("resume");
			s.check("resuming starts the source once", starts.length == 1 && starts[0] == "play", Std.string(starts));
			s.check("reported time after resuming never steps back", after.maxBack <= 30, 'largest step back ${after.maxBack} ms, from ${after.backAt} ms');
			source.dispose();
		};
		return s;
	}

	function playTogether(f:Fixture):Scenario {
		var s = new Scenario('play_together (${f.name})', f);
		var sources:Array<AudioSource> = [];
		var spread = 0.0, from = Std.int(f.seconds * 1000 / 4);
		s.steps = [
			once(() -> {
				for (i in 0...3) {
					var source = new AudioSource(AudioBuffer.fromFileStream(f.path));
					source.gain = 0;
					s.record.id(source);
					source.currentTime = from;
					sources.push(source);
				}
				s.record.mark("together");
				AudioSource.playTogether(sources);
			}),
			wait(0.5),
			once(() -> {
				var times = [for (source in sources) source.currentTime];
				var lo = times[0], hi = times[0];
				for (t in times) {
					if (t < lo) lo = t;
					if (t > hi) hi = t;
				}
				spread = hi - lo;
			})
		];
		s.finish = function() {
			for (i in 0...sources.length) {
				var starts = s.record.startsSince("together", i);
				s.check('track $i is started once, with the others', starts.length == 1 && starts[0] == "together", Std.string(starts));
				var q = s.record.played(s.record.queuedSince("together", i));
				checkContinuity(s, q, 'track $i');
				var expected = Std.int(from / 1000 * f.rate);
				s.check('track $i starts at its position', q.length > 0 && Math.abs(q[0].at - expected) <= f.rate / 100,
					q.length > 0 ? 'first buffer at frame ${q[0].at}, expected ${expected}' : "nothing queued");
			}
			s.check("the tracks stay together", spread <= 5, 'spread ${spread} ms');
			for (source in sources) source.dispose();
		};
		return s;
	}

	/** A song's resume from its pause menu: tracks that have played, paused, then started again together. **/
	function resumeTogether(f:Fixture):Scenario {
		var s = new Scenario('resume_together (${f.name})', f);
		var sources:Array<AudioSource> = [];
		var spread = 0.0, took = 0.0, pausedAt:Array<Int> = [], stopped:Array<Int> = [], resumed:Array<Int> = [];
		s.steps = [
			once(() -> {
				for (i in 0...3) {
					var source = new AudioSource(AudioBuffer.fromFileStream(f.path));
					source.gain = 0;
					s.record.id(source);
					sources.push(source);
				}
				AudioSource.playTogether(sources);
			}),
			wait(0.9),
			once(() -> {
				for (source in sources) source.pause();
				pausedAt = [for (source in sources) source.currentTime];
			}),
			wait(0.4),
			once(() -> {
				stopped = [for (source in sources) playingFrame(s, source)];
				s.record.mark("resume");
				took = -haxe.Timer.stamp();
				AudioSource.playTogether(sources);
				resumed = [for (source in sources) playingFrame(s, source)];
				took += haxe.Timer.stamp();
			}),
			wait(0.5),
			once(() -> {
				var times = [for (source in sources) source.currentTime];
				var lo = times[0], hi = times[0];
				for (t in times) {
					if (t < lo) lo = t;
					if (t > hi) hi = t;
				}
				spread = hi - lo;
			})
		];
		s.finish = function() {
			for (i in 0...sources.length) {
				var starts = s.record.startsSince("resume", i);
				s.check('track $i is started once, with the others', starts.length == 1 && starts[0] == "together", Std.string(starts));
				checkContinuity(s, s.record.played(s.record.queuedSince("", i)), 'track $i');
				s.check('track $i goes on after resuming', s.record.queuedSince("resume", i).length > 0);
				checkResumed(s, 'track $i: ', pausedAt[i], stopped[i], resumed[i], took);
			}
			s.check("the tracks stay together", spread <= 5, 'spread ${spread} ms');
			for (source in sources) source.dispose();
		};
		return s;
	}

	function stall(f:Fixture):Scenario {
		var s = new Scenario('stall (${f.name})', f);
		var source:AudioSource = null, after = newTime();
		s.steps = [
			once(() -> {
				source = new AudioSource(AudioBuffer.fromFileStream(f.path));
				source.gain = 0;
				s.record.id(source);
				source.play();
			}),
			wait(0.6),
			once(() -> {
				// Longer than the queued audio (three buffers, about 0.8 s): fed only from the main thread, OpenAL would run
				// out and stop the source
				Sys.sleep(1.5);
			}),
			playFor(() -> source, 1.0, after)
		];
		s.finish = function() {
			checkContinuity(s, s.record.played(s.record.queuedSince("")), "across the stall");
			var starts = [for (x in s.record.starts) x.how];
			s.check("the stream is fed through the stall, never starving", starts.length == 1 && starts[0] == "play", Std.string(starts));
			s.check("reported time after the stall never steps back", after.maxBack <= 30, 'largest step back ${after.maxBack} ms, from ${after.backAt} ms');
			source.dispose();
		};
		return s;
	}

	function inlineLoops(f:Fixture):Scenario {
		var s = new Scenario('inline_loops (${f.name})', f);
		var source:AudioSource = null, completes = 0;
		s.steps = [
			once(() -> {
				source = new AudioSource(AudioBuffer.fromFileStream(f.path));
				source.gain = 0;
				source.loops = 2;
				source.onComplete.add(() -> completes++);
				s.record.id(source);
				source.play();
			}),
			function() return completes > 0,
			wait(0.3)
		];
		s.timeout = f.seconds * 3 + 5;
		s.finish = function() {
			var q = s.record.played(s.record.queuedSince(""));
			var unmatched = [for (x in q) if (!x.matched) x];
			s.check("every queued buffer is the file's own audio", unmatched.length == 0, '${unmatched.length} of ${q.length} unmatched');
			var wraps = 0, breaks = [];
			for (i in 1...q.length) {
				var a = q[i - 1], b = q[i];
				if (b.segment != a.segment || b.at == a.at + a.frames) continue;
				if (b.at == 0 && a.at + a.frames >= f.frames - 1) wraps++;
				else breaks.push('${a.at + a.frames} -> ${b.at}');
			}
			s.check("wraps to the start twice", wraps == 2, '$wraps wraps');
			s.check("nothing repeated or skipped between wraps", breaks.length == 0, breaks.join(", "));
			s.check("started once", s.record.starts.length == 1, Std.string(s.record.starts));
			s.check("completes once", completes == 1, '$completes completions');
			source.dispose();
		};
		return s;
	}

	/**
		Graphaxe's infinite loop, started part way in: alone, each loop restarts where playback started (Flash's rule);
		with the whole sound as its range, each loop restarts at the beginning.
	**/
	function voiceLoop(f:Fixture, whole:Bool):Scenario {
		var s = new Scenario(whole ? 'voice_loop_range (${f.name})' : 'voice_loop_start (${f.name})', f);
		var voice:AudioVoice = null, sound:Sound = null, from = f.seconds * 2 / 3;
		s.steps = [
			once(() -> {
				Sound.stream(f.path, function(loaded) sound = loaded, e -> s.check("streams", false, Std.string(e)), engine);
				var options = new PlaybackOptions().withLoops(-1).withVolume(0);
				if (whole) options.withRange(0, sound.length);
				options.from(from);
				voice = engine.play(sound, options);
			}),
			wait(f.seconds - from + 1.0)
		];
		s.finish = function() {
			var q = s.record.played(s.record.queuedSince(""));
			var restart = -1;
			for (i in 1...q.length) if (q[i].source != q[0].source) {
				restart = i;
				break;
			}
			var expected = whole ? 0 : Std.int(from * f.rate);
			s.check("starts where asked", q.length > 0 && Math.abs(q[0].at - Std.int(from * f.rate)) <= f.rate / 100,
				q.length > 0 ? 'first buffer at frame ${q[0].at}' : "nothing queued");
			s.check(whole ? "loops back to the beginning" : "loops back to where it started",
				restart > 0 && Math.abs(q[restart].at - expected) <= f.rate / 100,
				restart > 0 ? 'loop restarted at frame ${q[restart].at}, expected ${expected}' : "never looped");
			if (voice != null) voice.stop();
		};
		return s;
	}

	/**
		Music the way a game's pause menu plays it: through the engine's music group, looping the whole sound from a point
		in its first half, its volume rising from silence a little every frame.
	**/
	function menuMusic(f:Fixture):Scenario {
		var s = new Scenario('menu_music (${f.name})', f);
		var voice:AudioVoice = null, sound:Sound = null, from = f.seconds / 3, last = 0.0;
		s.steps = [
			once(() -> {
				Sound.stream(f.path, function(loaded) sound = loaded, e -> s.check("streams", false, Std.string(e)), engine);
				voice = engine.playMusic(sound, new PlaybackOptions().withLoops(-1).withVolume(0).withRange(0, sound.length).from(from));
				last = haxe.Timer.stamp();
			}),
			function() {
				var now = haxe.Timer.stamp();
				if (voice.volume < 0.75) voice.volume = Math.min(0.75, voice.volume + 0.75 * (now - last) / 5);
				last = now;
				return now - s.started > 8;
			}
		];
		s.finish = function() {
			var q = s.record.played(s.record.queuedSince(""));
			checkContinuity(s, q, "the music");
			s.check("starts where asked", q.length > 0 && Math.abs(q[0].at - Std.int(from * f.rate)) <= f.rate / 100,
				q.length > 0 ? 'first buffer at frame ${q[0].at}, expected ${Std.int(from * f.rate)}' : "nothing queued");
			// Each loop starts a new source; none may be started twice
			var counts = new Map<Int, Int>();
			for (x in s.record.starts) counts.set(x.source, (counts.exists(x.source) ? counts.get(x.source) : 0) + 1);
			var twice = [for (source => n in counts) if (n > 1) source];
			s.check("no source started twice", twice.length == 0, Std.string([for (x in s.record.starts) x.how]));
			if (voice != null) voice.stop();
		};
		return s;
	}

	/**
		`Sound.readFrames` on a streamed Ogg (a spectrum display reading the song as it plays), while the stream plays:
		windows stepping as a 60 fps game does, overlapping as a 240 fps one does, a jump ahead and a jump back. Each window
		is compared with the full decode.
	**/
	function readStreamed(f:Fixture):Scenario {
		var s = new Scenario('read_streamed (${f.name})', f);
		var voice:AudioVoice = null, sound:Sound = null;
		final N = 256;
		var out = new haxe.ds.Vector<Float>(N * 2);
		function window(label:String, at:Int, into:{worst:Int, short:Int, where:String}):Void {
			var read = sound.readFrames(at, N, out);
			if (read < N) into.short++;
			for (i in 0...read) for (c in 0...f.reference.channels) {
				var d = Std.int(Math.abs(Math.round(out[i * f.reference.channels + c] * 32768) - f.sampleAt(at + i, c)));
				if (d > into.worst) {
					into.worst = d;
					into.where = '$label frame ${at + i}';
				}
			}
		}
		s.steps = [
			once(() -> {
				Sound.stream(f.path, function(loaded) sound = loaded, e -> s.check("streams", false, Std.string(e)), engine);
				voice = engine.play(sound, new PlaybackOptions().withVolume(0));
			}),
			wait(0.5),
			once(() -> {
				var step60 = {worst: 0, short: 0, where: ""}, step240 = {worst: 0, short: 0, where: ""};
				var ahead = {worst: 0, short: 0, where: ""}, back = {worst: 0, short: 0, where: ""};
				var at = 0;
				for (_ in 0...120) {
					window("60 fps", at, step60);
					at += Std.int(f.rate / 60);
				}
				for (_ in 0...240) {
					window("240 fps", at, step240);
					at += Std.int(f.rate / 240);
				}
				var far = Std.int(f.frames * 0.75);
				for (i in 0...30) window("after a jump ahead", far + i * 735, ahead);
				var early = Std.int(f.rate / 2);
				for (i in 0...30) window("after a jump back", early + i * 735, back);
				var tolerance = TOLERANCE_OGG;
				for (pair in [{name: "stepping at 60 fps", r: step60}, {name: "overlapping at 240 fps", r: step240},
					{name: "after a jump ahead", r: ahead}, {name: "after a jump back", r: back}])
					s.check('${pair.name}: every window is the file\'s audio', pair.r.short == 0 && pair.r.worst <= tolerance,
						'largest difference ${pair.r.worst} at ${pair.r.where}, ${pair.r.short} short reads');
				var end = sound.readFrames(f.frames - 100, N, out);
				s.check("reads stop at the end", end == 100, '$end frames read 100 before the end');
			})
		];
		s.finish = function() {
			if (voice != null) voice.stop();
		};
		return s;
	}

	public function report():Dynamic {
		var list = [];
		var success = true;
		for (s in scenarios) {
			if (!s.ok) success = false;
			list.push({name: s.name, ok: s.ok, checks: [for (c in s.checks) {name: c.name, ok: c.ok, detail: c.detail}]});
		}
		return {complete: true, success: success, scenarios: list};
	}

	public function summary():String {
		var lines = [];
		var failed = 0;
		for (s in scenarios) {
			lines.push((s.ok ? "PASS " : "FAIL ") + s.name);
			for (c in s.checks) if (!c.ok) {
				failed++;
				lines.push('     x ${c.name}: ${c.detail}');
			}
		}
		lines.push(failed == 0 ? 'All ${scenarios.length} scenarios passed' : '$failed checks failed');
		return lines.join("\n");
	}
}
