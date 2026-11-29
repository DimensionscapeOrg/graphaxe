package cases.audio;

import gx.audio.AudioEngine;
import gx.audio.AudioStream;
import gx.audio.PlaybackOptions;
import gx.audio._internal.AudioBackend;
import gx.audio._internal.AudioClipData;
import gx.audio._internal.AudioStreamHandle;
import gx.audio._internal.AudioVoiceHandle;
import gx.audio._internal.StreamingAudioBackend;
import gx.errors.ArgumentError;
import gx.errors.StateError;
import haxe.io.Bytes;
import utest.Assert;
import utest.Test;

class AudioStreamTest extends Test
{
	public function testPushQueuesFramesUpToTheCapacity():Void
	{
		var backend = new FakeStreamingBackend();
		var engine = new AudioEngine(backend);
		var stream = new AudioStream(32000, 2, null, engine, 1000);
		var samples = Bytes.alloc(600 * 4);
		Assert.equals(600, stream.push(samples, 600));
		Assert.equals(400, stream.push(samples, 600));
		Assert.equals(0, stream.push(samples, 600));
		Assert.equals(1000, stream.queuedFrames);
		Assert.floatEquals(1000 / 32000, stream.queuedTime);
		backend.lastHandle.consume(250);
		Assert.equals(750, stream.queuedFrames);
		Assert.equals(250, stream.push(samples, 600));
		Assert.equals(4 * 600, backend.lastHandle.lastByteOffset + 600 * 4);
		engine.dispose();
	}

	public function testPushReadsFromTheByteOffsetAndChecksTheRange():Void
	{
		var backend = new FakeStreamingBackend();
		var engine = new AudioEngine(backend);
		var stream = new AudioStream(22050, 1, null, engine);
		var samples = Bytes.alloc(100);
		Assert.equals(10, stream.push(samples, 10, 80));
		Assert.equals(80, backend.lastHandle.lastByteOffset);
		Assert.raises(function() stream.push(samples, 11, 80), ArgumentError);
		Assert.raises(function() stream.push(samples, -1), ArgumentError);
		Assert.raises(function() stream.push(null, 1), ArgumentError);
		Assert.equals(0, stream.push(samples, 0));
		engine.dispose();
	}

	public function testGainFollowsVolumeGroupAndMute():Void
	{
		var backend = new FakeStreamingBackend();
		var engine = new AudioEngine(backend);
		var stream = new AudioStream(48000, 2, engine.music);
		var handle = backend.lastHandle;
		Assert.isTrue(stream.engine == engine);
		Assert.isTrue(stream.group == engine.music);
		stream.volume = 0.5;
		engine.music.volume = 0.5;
		Assert.floatEquals(0.25, handle.gain);
		engine.muted = true;
		Assert.floatEquals(0.0, handle.gain);
		engine.muted = false;
		engine.volume = 0.5;
		Assert.floatEquals(0.125, handle.gain);
		stream.pan = -3.0;
		Assert.floatEquals(-1.0, stream.pan);
		Assert.floatEquals(-1.0, handle.pan);
		engine.dispose();
	}

	public function testStartThresholdDefaultsToFiftyMillisecondsWithinTheCapacity():Void
	{
		var backend = new FakeStreamingBackend();
		var engine = new AudioEngine(backend);
		var stream = new AudioStream(32000, 2, null, engine);
		Assert.equals(16000, stream.capacity);
		Assert.equals(1600, stream.startThreshold);
		Assert.equals(1600, backend.lastHandle.startThreshold);
		stream.startThreshold = 100000;
		Assert.equals(16000, stream.startThreshold);
		stream.startThreshold = -5;
		Assert.equals(0, backend.lastHandle.startThreshold);
		engine.dispose();
	}

	public function testPlayPauseAndStopReachTheBackend():Void
	{
		var backend = new FakeStreamingBackend();
		var engine = new AudioEngine(backend);
		var stream = new AudioStream(32000, 2, null, engine);
		var handle = backend.lastHandle;
		Assert.isFalse(stream.isPlaying);
		stream.push(Bytes.alloc(400), 100);
		stream.play();
		Assert.isTrue(stream.isPlaying);
		Assert.equals(1, handle.playCount);
		stream.pause();
		Assert.isFalse(stream.isPlaying);
		Assert.equals(1, handle.pauseCount);
		Assert.equals(100, stream.queuedFrames);
		stream.stop();
		Assert.equals(1, handle.stopCount);
		Assert.equals(0, stream.queuedFrames);
		engine.dispose();
	}

	public function testPauseAllResumeAllAndStopAllReachStreamsInTheGroup():Void
	{
		var backend = new FakeStreamingBackend();
		var engine = new AudioEngine(backend);
		var effects = new AudioStream(32000, 2, engine.soundEffects);
		var music = new AudioStream(32000, 2, engine.music);
		var idle = new AudioStream(32000, 2, engine.soundEffects);
		effects.play();
		music.play();
		engine.pauseAll(engine.soundEffects);
		Assert.isFalse(effects.isPlaying);
		Assert.isTrue(music.isPlaying);
		engine.resumeAll();
		Assert.isTrue(effects.isPlaying);
		Assert.isTrue(music.isPlaying);
		// A stream nobody played is not started by resumeAll.
		Assert.isFalse(idle.isPlaying);
		engine.stopAll();
		Assert.isFalse(effects.isPlaying);
		Assert.isFalse(music.isPlaying);
		engine.resumeAll();
		Assert.isFalse(effects.isPlaying);
		engine.dispose();
	}

	public function testDeviceRecoveryOpensANewOutputAndPlaysOn():Void
	{
		var backend = new FakeStreamingBackend();
		var engine = new AudioEngine(backend);
		var stream = new AudioStream(32000, 2, null, engine);
		stream.volume = 0.5;
		stream.play();
		var first = backend.lastHandle;
		first.underrunCount = 2;
		@:privateAccess engine.__prepareVoicesForDeviceRecovery();
		Assert.isTrue(first.disposed);
		Assert.isFalse(stream.hasOutput);
		Assert.equals(0, stream.push(Bytes.alloc(40), 10));
		Assert.equals(0, stream.queuedFrames);
		@:privateAccess engine.__restoreAfterDeviceRecovery();
		var second = backend.lastHandle;
		Assert.isFalse(first == second);
		Assert.isTrue(stream.hasOutput);
		Assert.equals(1, second.playCount);
		Assert.floatEquals(0.5, second.gain);
		Assert.equals(2, stream.underruns);
		engine.dispose();
	}

	public function testDisposeLetsGoOfTheOutputAndLeavesTheEngine():Void
	{
		var backend = new FakeStreamingBackend();
		var engine = new AudioEngine(backend);
		var stream = new AudioStream(32000, 2, null, engine);
		var kept = new AudioStream(32000, 1, null, engine);
		Assert.equals(2, engine.getStreams().length);
		var handle = backend.handles[0];
		stream.dispose();
		Assert.isTrue(handle.disposed);
		Assert.isTrue(stream.disposed);
		Assert.equals(1, engine.getStreams().length);
		Assert.raises(function() stream.push(Bytes.alloc(4), 1), StateError);
		Assert.raises(function() stream.play(), StateError);
		stream.stop();
		engine.dispose();
		Assert.isTrue(kept.disposed);
		Assert.isTrue(backend.handles[1].disposed);
		Assert.raises(function() new AudioStream(32000, 2, null, engine), StateError);
	}

	public function testArgumentsAreChecked():Void
	{
		var backend = new FakeStreamingBackend();
		var engine = new AudioEngine(backend);
		var other = new AudioEngine(new FakeStreamingBackend());
		Assert.raises(function() new AudioStream(4000, 2, null, engine), ArgumentError);
		Assert.raises(function() new AudioStream(32000, 3, null, engine), ArgumentError);
		Assert.raises(function() new AudioStream(32000, 2, null, engine, -1), ArgumentError);
		var stream = new AudioStream(32000, 2, null, engine);
		Assert.raises(function() stream.group = other.music, ArgumentError);
		stream.group = null;
		Assert.isTrue(stream.group == engine.soundEffects);
		engine.dispose();
		other.dispose();
	}

	public function testABackendThatCannotStreamIsReported():Void
	{
		var engine = new AudioEngine(new FakeClipBackend());
		Assert.raises(function() new AudioStream(32000, 2, null, engine), StateError);
		Assert.equals(0, engine.getStreams().length);
		engine.dispose();
	}

	public function testAFailedOutputLeavesAStreamWithoutOutput():Void
	{
		var backend = new FakeStreamingBackend();
		backend.failNext = true;
		var engine = new AudioEngine(backend);
		var stream = new AudioStream(32000, 2, null, engine);
		Assert.isFalse(stream.hasOutput);
		Assert.equals(0, stream.push(Bytes.alloc(40), 10));
		stream.play();
		Assert.isTrue(stream.isPlaying);
		engine.dispose();
	}
}

private class FakeClipBackend implements AudioBackend
{
	public function new() {}

	public function createVoice(data:AudioClipData, options:PlaybackOptions, onComplete:Void->Void):AudioVoiceHandle
		return null;

	public function disposeClip(data:AudioClipData):Void {}

	public function loadClip(path:String, onComplete:AudioClipData->Void, onError:Dynamic->Void):Void
		onError("No clips here: " + path);

	public function streamClip(path:String, onComplete:AudioClipData->Void, onError:Dynamic->Void):Void
		onError("No clips here: " + path);

	public function readFrames(data:AudioClipData, startFrame:Int, frameCount:Int, out:haxe.ds.Vector<Float>):Int
		return 0;

	public function setDistanceModel(value:gx.audio.AudioDistanceModel):Void {}

	public function setDopplerFactor(value:Float):Void {}

	public function setListener(listener:gx.audio.AudioListener):Void {}

	public function setSpeedOfSound(value:Float):Void {}

	public function startTogether(start:Void->Void):Void
		start();
}

private class FakeStreamingBackend extends FakeClipBackend implements StreamingAudioBackend
{
	public var failNext:Bool = false;
	public var handles:Array<FakeStreamHandle> = [];
	public var lastHandle(get, never):FakeStreamHandle;

	public function createStream(sampleRate:Int, channels:Int, capacity:Int):AudioStreamHandle
	{
		if (failNext)
		{
			failNext = false;
			throw "no device";
		}
		var handle = new FakeStreamHandle(capacity);
		handles.push(handle);
		return handle;
	}

	function get_lastHandle():FakeStreamHandle
		return handles[handles.length - 1];
}

private class FakeStreamHandle implements AudioStreamHandle
{
	public var gain(get, set):Float;
	public var startThreshold(get, set):Int;

	public var capacity:Int;
	public var disposed:Bool = false;
	public var lastByteOffset:Int = -1;
	public var pan:Float = 0.0;
	public var pauseCount:Int = 0;
	public var playCount:Int = 0;
	public var queued:Int = 0;
	public var stopCount:Int = 0;
	public var underrunCount:Int = 0;

	var gainValue:Float = 1.0;
	var thresholdValue:Int = 0;

	public function new(capacity:Int)
	{
		this.capacity = capacity;
	}

	/** Pretends `frames` were heard. */
	public function consume(frames:Int):Void
	{
		queued -= frames;
	}

	public function setPan(value:Float):Void
		pan = value;

	public function push(samples:Bytes, frames:Int, byteOffset:Int):Int
	{
		lastByteOffset = byteOffset;
		var room = capacity - queued;
		var n = frames < room ? frames : room;
		queued += n;
		return n;
	}

	public function queuedFrames():Int
		return queued;

	public function underruns():Int
		return underrunCount;

	public function play():Void
		playCount++;

	public function pause():Void
		pauseCount++;

	public function stop():Void
	{
		stopCount++;
		queued = 0;
	}

	public function dispose():Void
		disposed = true;

	function get_gain():Float
		return gainValue;

	function set_gain(value:Float):Float
		return gainValue = value;

	function get_startThreshold():Int
		return thresholdValue;

	function set_startThreshold(value:Int):Int
		return thresholdValue = value;
}
