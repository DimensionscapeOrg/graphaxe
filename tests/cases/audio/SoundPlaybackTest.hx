package cases.audio;

import gx.audio.AudioEngine;
import gx.audio.AudioGroup;
import gx.audio.AudioVoice;
import gx.audio.ISound;
import gx.audio.PlaybackOptions;
import gx.audio.Sound;
import gx.audio.SoundChannel;
import gx.audio.SoundTransform;
import gx.audio._internal.AudioBackend;
import gx.audio._internal.AudioClipData;
import gx.audio._internal.AudioVoiceHandle;
import gx.events.Event;
import utest.Assert;
import utest.Test;

class SoundPlaybackTest extends Test
{
	public function testSoundMetadataAndInterfaceContractReflectLoadedClip():Void
	{
		var backend = new FakePlaybackBackend();
		var engine = new AudioEngine(backend);
		var sound = loadSound(engine, "assets/sfx/beep.ogg");
		var contract:ISound = sound;

		Assert.equals(1, backend.loadedPaths.length);
		Assert.equals("assets/sfx/beep.ogg", backend.loadedPaths[0]);
		Assert.equals(2, sound.channels);
		Assert.floatEquals(1.25, sound.length);
		Assert.equals("assets/sfx/beep.ogg", sound.path);
		Assert.equals(44100, sound.sampleRate);
		Assert.isFalse(sound.streaming);
		Assert.floatEquals(sound.length, contract.length);

		sound.dispose();
		Assert.equals(backend.clipData, backend.disposedClip);
		Assert.equals(0, sound.channels);
		Assert.floatEquals(0.0, sound.length);
		Assert.isNull(sound.path);
		Assert.equals(0, sound.sampleRate);
		Assert.isFalse(sound.streaming);
		Assert.isNull(contract.play());

		engine.dispose();
	}

	public function testReadFramesCopiesInterleavedSamplesUntilTheEnd():Void
	{
		var backend = new FakePlaybackBackend();
		var engine = new AudioEngine(backend);
		var sound = loadSound(engine, "assets/sfx/beep.ogg");
		var out = new haxe.ds.Vector<Float>(8);

		Assert.equals(2, sound.readFrames(1, 4, out));
		Assert.floatEquals(0.2, out[0]);
		Assert.floatEquals(0.5, out[3]);
		Assert.equals(0, sound.readFrames(3, 4, out));
		Assert.equals(0, sound.readFrames(-1, 4, out));

		sound.dispose();
		Assert.equals(0, sound.readFrames(0, 2, out));
		engine.dispose();
	}

	public function testDecodedSamplesBelowZeroAreBelowZero():Void
	{
		var out = new haxe.ds.Vector<Float>(3);
		Assert.equals(3, readSamples([0x00, 0x80, 0xFF, 0xFF, 0x00, 0x40], 16, out));
		Assert.floatEquals(-1.0, out[0]);
		Assert.floatEquals(-1 / 32768, out[1]);
		Assert.floatEquals(0.5, out[2]);
		Assert.equals(3, readSamples([0x00, 0x80, 0xC0], 8, out));
		Assert.floatEquals(-1.0, out[0]);
		Assert.floatEquals(0.0, out[1]);
		Assert.floatEquals(0.5, out[2]);
	}

	/** Those of a sound decoded to the bytes `data`, as Lime's is on native targets. */
	private static function readSamples(data:Array<Int>, bits:Int, out:haxe.ds.Vector<Float>):Int
	{
		var buffer = new lime.media.AudioBuffer();
		buffer.data = new lime.utils.UInt8Array(data);
		buffer.channels = 1;
		buffer.bitsPerSample = bits;
		return new gx._internal.lime.audio.LimeAudioBackend().readFrames(new AudioClipData(buffer, 0, 44100, 1, bits, "beep", false), 0, 3, out);
	}

	public function testSoundChannelStateAndCompletionFlowThroughAudioVoicePlayback():Void
	{
		var backend = new FakePlaybackBackend();
		var engine = new AudioEngine(backend);
		var contract:ISound = loadSound(engine, "assets/sfx/beep.ogg");
		var initialTransform = new SoundTransform(0.5, 2.0);
		var channel:SoundChannel = contract.play(1.5, -3, initialTransform);
		var completeCount = 0;

		channel.addEventListener(Event.SOUND_COMPLETE, function(_:Event):Void
		{
			completeCount++;
		});

		Assert.notNull(channel);
		Assert.isTrue(channel.isPlaying);
		Assert.isFalse(channel.isComplete);
		Assert.equals(1, engine.voiceCount);
		Assert.floatEquals(1.5, channel.position);
		Assert.floatEquals(0.5, channel.soundTransform.volume);
		Assert.floatEquals(1.0, channel.soundTransform.pan);
		Assert.floatEquals(0.5, backend.lastHandle.gain);
		Assert.equals(-1, backend.lastHandle.loops);
		Assert.floatEquals(1.0, backend.lastHandle.pan);

		channel.pause();
		Assert.isFalse(channel.isPlaying);
		Assert.equals(1, backend.lastHandle.pauseCount);

		channel.resume();
		Assert.isTrue(channel.isPlaying);
		Assert.equals(1, backend.lastHandle.resumeCount);

		channel.position = -2.0;
		Assert.floatEquals(0.0, channel.position);
		Assert.floatEquals(0.0, backend.lastHandle.position);

		var replacement = new SoundTransform(0.25, -4.0);
		channel.soundTransform = replacement;
		var clonedTransform = channel.soundTransform;
		Assert.isTrue(clonedTransform != replacement);
		Assert.floatEquals(0.25, clonedTransform.volume);
		Assert.floatEquals(-1.0, clonedTransform.pan);
		Assert.floatEquals(0.25, backend.lastHandle.gain);
		Assert.floatEquals(-1.0, backend.lastHandle.pan);

		backend.lastHandle.complete();
		Assert.isFalse(channel.isPlaying);
		Assert.isTrue(channel.isComplete);
		Assert.equals(1, completeCount);
		Assert.equals(0, engine.voiceCount);

		engine.dispose();
	}

	public function testGetVoicesListsPlayingAndPausedVoicesUntilTheyEnd():Void
	{
		var backend = new FakePlaybackBackend();
		var engine = new AudioEngine(backend);
		var sound = loadSound(engine, "assets/sfx/beep.ogg");
		var music = engine.playMusic(sound);
		var effect = engine.playEffect(sound);
		var voices = engine.getVoices();

		Assert.equals(2, voices.length);
		Assert.isTrue(voices.indexOf(music) >= 0 && voices.indexOf(effect) >= 0);
		voices.pop();
		Assert.equals(2, engine.getVoices().length);

		music.pause();
		Assert.equals(2, engine.getVoices().length);
		effect.stop();
		Assert.equals(1, engine.getVoices().length);
		Assert.equals(music, engine.getVoices()[0]);
		Assert.equals(engine.music, engine.getVoices()[0].group);

		music.stop();
		Assert.equals(0, engine.getVoices().length);
		Assert.isTrue(AudioEngine.getEngines().indexOf(engine) >= 0);
		engine.dispose();
		Assert.equals(-1, AudioEngine.getEngines().indexOf(engine));
	}

	public function testAudioVoiceRefreshesHandleFromSpatialAndGroupState():Void
	{
		var backend = new FakePlaybackBackend();
		var engine = new AudioEngine(backend);
		var sound = loadSound(engine, "assets/sfx/beep.ogg");
		var options = new PlaybackOptions();
		options.inGroup(engine.music);
		options.withVolume(0.8);
		options.withPan(-0.2);
		options.withPitch(0.5);
		options.withLoops(3);
		options.referenceDistance = 2.0;
		options.rolloffFactor = 0.5;
		options.maxDistance = 10.0;
		options.at(40.0, 41.0, 42.0);

		var voice:AudioVoice = sound.playAt(1.0, 2.0, 3.0, options);

		Assert.notNull(voice);
		Assert.equals(sound, voice.sound);
		Assert.equals(engine.music, voice.group);
		Assert.isTrue(voice.spatial);
		Assert.floatEquals(1.0, voice.x);
		Assert.floatEquals(2.0, voice.y);
		Assert.floatEquals(3.0, voice.z);
		Assert.floatEquals(0.8, voice.volume);
		Assert.floatEquals(-0.2, voice.pan);
		Assert.floatEquals(0.5, voice.pitch);
		Assert.equals(3, voice.loops);
		Assert.floatEquals(2.0, voice.referenceDistance);
		Assert.floatEquals(0.5, voice.rolloffFactor);
		Assert.floatEquals(10.0, voice.maxDistance);

		Assert.floatEquals(0.8, backend.lastHandle.gain);
		Assert.equals(3, backend.lastHandle.loops);
		Assert.floatEquals(0.5, backend.lastHandle.pitch);
		Assert.floatEquals(-0.2, backend.lastHandle.pan);
		Assert.isTrue(backend.lastHandle.spatialEnabled);
		Assert.floatEquals(1.0, backend.lastHandle.spatialX);
		Assert.floatEquals(2.0, backend.lastHandle.spatialY);
		Assert.floatEquals(3.0, backend.lastHandle.spatialZ);
		Assert.floatEquals(2.0, backend.lastHandle.referenceDistance);
		Assert.floatEquals(0.5, backend.lastHandle.rolloffFactor);
		Assert.floatEquals(10.0, backend.lastHandle.maxDistance);

		engine.music.volume = 0.5;
		Assert.floatEquals(0.4, backend.lastHandle.gain);

		voice.group = null;
		Assert.equals(engine.soundEffects, voice.group);
		Assert.floatEquals(0.8, backend.lastHandle.gain);

		voice.loops = -3;
		voice.maxDistance = -7.0;
		voice.pitch = 0.0;
		voice.referenceDistance = 0.0;
		voice.rolloffFactor = -2.0;
		voice.pan = 3.0;
		voice.gain = 0.25;
		voice.x = 7.0;
		voice.y = 8.0;
		voice.z = 9.0;
		voice.spatial = false;

		Assert.equals(-1, voice.loops);
		// maxDistance never drops below referenceDistance, which was 2.0 when it was set.
		Assert.floatEquals(2.0, voice.maxDistance);
		Assert.floatEquals(1.0, voice.pitch);
		Assert.floatEquals(1.0, voice.referenceDistance);
		Assert.floatEquals(0.0, voice.rolloffFactor);
		Assert.floatEquals(1.0, voice.pan);
		Assert.floatEquals(0.25, voice.volume);
		Assert.floatEquals(7.0, voice.x);
		Assert.floatEquals(8.0, voice.y);
		Assert.floatEquals(9.0, voice.z);
		Assert.isFalse(voice.spatial);

		Assert.floatEquals(0.25, backend.lastHandle.gain);
		Assert.equals(-1, backend.lastHandle.loops);
		Assert.floatEquals(1.0, backend.lastHandle.pitch);
		Assert.floatEquals(1.0, backend.lastHandle.pan);
		Assert.isFalse(backend.lastHandle.spatialEnabled);
		Assert.floatEquals(7.0, backend.lastHandle.spatialX);
		Assert.floatEquals(8.0, backend.lastHandle.spatialY);
		Assert.floatEquals(9.0, backend.lastHandle.spatialZ);
		Assert.floatEquals(1.0, backend.lastHandle.referenceDistance);
		Assert.floatEquals(0.0, backend.lastHandle.rolloffFactor);
		Assert.floatEquals(2.0, backend.lastHandle.maxDistance);

		voice.stop();
		Assert.isFalse(voice.isPlaying);
		Assert.isFalse(voice.isComplete);
		Assert.equals(0, engine.voiceCount);
		Assert.equals(1, backend.lastHandle.stopCount);
		Assert.equals(1, backend.lastHandle.disposeCount);

		engine.dispose();
	}

	public function testStreamedSoundsLoadThroughTheBackendsStreamPath():Void
	{
		var backend = new FakePlaybackBackend();
		var engine = new AudioEngine(backend);
		var streamed:Sound = null;
		Sound.stream("songs/long-Inst.ogg", function(sound:Sound):Void
		{
			streamed = sound;
		}, null, engine);

		Assert.notNull(streamed);
		Assert.equals(0, backend.loadedPaths.length);
		Assert.equals("songs/long-Inst.ogg", backend.streamedPaths[0]);
		Assert.isTrue(streamed.streaming);
		Assert.floatEquals(180.0, streamed.length);
		Assert.equals("songs/long-Inst.ogg", streamed.path);

		var loaded = loadSound(engine, "assets/sfx/beep.ogg");
		Assert.isFalse(loaded.streaming);
		Assert.equals(1, backend.streamedPaths.length);

		engine.dispose();
	}

	public function testRangesReachTheBackendAndSurviveDeviceRecovery():Void
	{
		var backend = new FakePlaybackBackend();
		var engine = new AudioEngine(backend);
		var sound = loadSound(engine, "assets/sfx/beep.ogg");
		var options = new PlaybackOptions().withRange(0.25, 1.0).withLoops(-1);

		Assert.floatEquals(0.25, options.startTime);
		Assert.floatEquals(0.25, options.clone().rangeStart);
		Assert.floatEquals(1.0, options.clone().rangeEnd);

		var voice = sound.playWith(options);
		Assert.notNull(voice);
		Assert.floatEquals(0.25, backend.lastRangeStart);
		Assert.floatEquals(1.0, backend.lastRangeEnd);
		Assert.floatEquals(0.25, backend.lastStartTime);

		backend.lastHandle.position = 0.6;
		@:privateAccess engine.__prepareVoicesForDeviceRecovery();
		@:privateAccess engine.__restoreAfterDeviceRecovery();
		Assert.equals(2, backend.voiceCount);
		Assert.floatEquals(0.25, backend.lastRangeStart);
		Assert.floatEquals(1.0, backend.lastRangeEnd);
		Assert.floatEquals(0.25, backend.lastStartTime);
		Assert.floatEquals(0.6, backend.lastHandle.position);

		options.reset();
		Assert.floatEquals(0.0, options.rangeStart);
		Assert.floatEquals(0.0, options.rangeEnd);

		engine.dispose();
	}

	private static function loadSound(engine:AudioEngine, path:String):Sound
	{
		var loaded:Sound = null;
		engine.load(path, function(sound:Sound):Void
		{
			loaded = sound;
		});
		Assert.notNull(loaded);
		return loaded;
	}
}

private class FakePlaybackBackend implements AudioBackend
{
	public var clipData(default, null):AudioClipData;
	public var disposedClip:AudioClipData = null;
	public var lastHandle:FakeVoiceHandle = null;
	public var loadedPaths:Array<String> = [];
	public var streamedPaths:Array<String> = [];
	public var lastRangeStart:Float = -1.0;
	public var lastRangeEnd:Float = -1.0;
	public var lastStartTime:Float = -1.0;
	public var voiceCount:Int = 0;

	public function new()
	{
		clipData = new AudioClipData("clip-native", 1.25, 44100, 2, 16, "assets/sfx/beep.ogg", false);
	}

	public function createVoice(data:AudioClipData, options:PlaybackOptions, onComplete:Void->Void):AudioVoiceHandle
	{
		lastRangeStart = options.rangeStart;
		lastRangeEnd = options.rangeEnd;
		lastStartTime = options.startTime;
		voiceCount++;
		lastHandle = new FakeVoiceHandle(options.startTime, onComplete);
		lastHandle.loops = options.loops;
		return lastHandle;
	}

	public function streamClip(path:String, onComplete:AudioClipData->Void, onError:Dynamic->Void):Void
	{
		streamedPaths.push(path);
		onComplete(new AudioClipData(null, 180.0, 44100, 2, 16, path, true));
	}

	public function disposeClip(data:AudioClipData):Void
	{
		disposedClip = data;
	}

	/** Pretends three stereo frames are decoded, each sample its own index. */
	public function readFrames(data:AudioClipData, startFrame:Int, frameCount:Int, out:haxe.ds.Vector<Float>):Int
	{
		var frames = Std.int(Math.min(frameCount, 3 - startFrame));
		if (frames <= 0) return 0;
		for (i in 0...frames * 2) out[i] = (startFrame * 2 + i) / 10;
		return frames;
	}

	public function loadClip(path:String, onComplete:AudioClipData->Void, onError:Dynamic->Void):Void
	{
		loadedPaths.push(path);
		if (path == clipData.sourcePath) onComplete(clipData);
		else onError("Unknown clip: " + path);
	}

	public function setDistanceModel(value:gx.audio.AudioDistanceModel):Void {}
	public function setDopplerFactor(value:Float):Void {}
	public function setListener(listener:gx.audio.AudioListener):Void {}
	public function setSpeedOfSound(value:Float):Void {}

	public function startTogether(start:Void->Void):Void
	{
		start();
	}
}

private class FakeVoiceHandle implements AudioVoiceHandle
{
	public var disposeCount:Int = 0;
	public var pauseCount:Int = 0;
	public var resumeCount:Int = 0;
	public var stopCount:Int = 0;
	public var pan:Float = 0.0;
	public var spatialEnabled:Bool = false;
	public var spatialX:Float = 0.0;
	public var spatialY:Float = 0.0;
	public var spatialZ:Float = 0.0;
	public var referenceDistance:Float = 0.0;
	public var rolloffFactor:Float = 0.0;
	public var maxDistance:Float = 0.0;

	public var gain(get, set):Float;
	public var loops(get, set):Int;
	public var pitch(get, set):Float;
	public var position(get, set):Float;

	private var gainValue:Float = 1.0;
	private var loopsValue:Int = 0;
	private var pitchValue:Float = 1.0;
	private var positionValue:Float = 0.0;
	private var onComplete:Void->Void;

	public function new(startPosition:Float, onComplete:Void->Void)
	{
		positionValue = startPosition;
		this.onComplete = onComplete;
	}

	public function complete():Void
	{
		if (onComplete != null) onComplete();
	}

	public function dispose():Void
	{
		disposeCount++;
	}

	public function pause():Void
	{
		pauseCount++;
	}

	public function resume():Void
	{
		resumeCount++;
	}

	public function setPan(value:Float):Void
	{
		pan = value;
	}

	public function setSpatial(enabled:Bool, x:Float, y:Float, z:Float, referenceDistance:Float, rolloffFactor:Float, maxDistance:Float):Void
	{
		spatialEnabled = enabled;
		spatialX = x;
		spatialY = y;
		spatialZ = z;
		this.referenceDistance = referenceDistance;
		this.rolloffFactor = rolloffFactor;
		this.maxDistance = maxDistance;
	}

	public function stop():Void
	{
		stopCount++;
	}

	private function get_gain():Float
	{
		return gainValue;
	}

	private function set_gain(value:Float):Float
	{
		return gainValue = value;
	}

	private function get_loops():Int
	{
		return loopsValue;
	}

	private function set_loops(value:Int):Int
	{
		return loopsValue = value;
	}

	private function get_pitch():Float
	{
		return pitchValue;
	}

	private function set_pitch(value:Float):Float
	{
		return pitchValue = value;
	}

	private function get_position():Float
	{
		return positionValue;
	}

	private function set_position(value:Float):Float
	{
		return positionValue = value;
	}
}
