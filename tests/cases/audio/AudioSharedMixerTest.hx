package cases.audio;

import gx.audio.AudioDistanceModel;
import gx.audio.AudioEngine;
import gx.audio.AudioGroup;
import gx.audio.AudioVoice;
import gx.audio.PlaybackOptions;
import gx.audio.Sound;
import gx.audio.SoundMixer;
import gx.audio._internal.AudioBackend;
import gx.audio._internal.AudioClipData;
import gx.audio._internal.AudioVoiceHandle;
import utest.Assert;
import utest.Test;

class AudioSharedMixerTest extends Test
{
	private var previousShared:AudioEngine;
	private var sharedEngine:AudioEngine;
	private var backend:MixerFakePlaybackBackend;

	public function setup():Void
	{
		@:privateAccess previousShared = AudioEngine.sharedValue;
		backend = new MixerFakePlaybackBackend();
		sharedEngine = new AudioEngine(backend);
		@:privateAccess AudioEngine.sharedValue = sharedEngine;
	}

	public function teardown():Void
	{
		var currentShared:AudioEngine = null;
		@:privateAccess currentShared = AudioEngine.sharedValue;
		if (currentShared == sharedEngine)
		{
			@:privateAccess AudioEngine.sharedValue = previousShared;
		}
		if (sharedEngine != null && sharedEngine != previousShared)
		{
			sharedEngine.dispose();
		}
		sharedEngine = null;
		backend = null;
		previousShared = null;
	}

	public function testSoundMixerDelegatesSharedAccessorsToAudioEngine():Void
	{
		Assert.equals(sharedEngine.listener, SoundMixer.listener);
		Assert.equals(sharedEngine.master, SoundMixer.master);
		Assert.equals(sharedEngine.music, SoundMixer.music);
		Assert.equals(sharedEngine.soundEffects, SoundMixer.soundEffects);

		SoundMixer.distanceModel = null;
		SoundMixer.dopplerFactor = -3.0;
		SoundMixer.speedOfSound = 0.0;
		SoundMixer.volume = 0.6;
		SoundMixer.muted = true;

		Assert.equals(AudioDistanceModel.INVERSE_CLAMPED, SoundMixer.distanceModel);
		Assert.equals(AudioDistanceModel.INVERSE_CLAMPED, sharedEngine.distanceModel);
		Assert.floatEquals(0.0, SoundMixer.dopplerFactor);
		Assert.floatEquals(343.3, SoundMixer.speedOfSound);
		Assert.floatEquals(0.6, SoundMixer.volume);
		Assert.isTrue(SoundMixer.muted);
		Assert.isTrue(sharedEngine.muted);

		SoundMixer.muted = false;
		Assert.isFalse(sharedEngine.muted);
	}

	public function testSoundMixerRoutesPlaybackAndFilteredControlThroughSharedEngine():Void
	{
		var sound = loadSharedSound("assets/music/theme.ogg");
		var options = new PlaybackOptions();
		options.inGroup(sharedEngine.music.createGroup("dialogue"));
		options.withVolume(0.5);

		var defaultVoice:AudioVoice = SoundMixer.play(sound);
		var musicVoice:AudioVoice = SoundMixer.playMusic(sound);
		var customVoice:AudioVoice = SoundMixer.play(sound, options);
		var effectVoice:AudioVoice = SoundMixer.playEffect(sound);

		Assert.equals(sharedEngine.soundEffects, defaultVoice.group);
		Assert.equals(sharedEngine.music, musicVoice.group);
		Assert.equals("dialogue", customVoice.group.name);
		Assert.equals(sharedEngine.music, customVoice.group.parent);
		Assert.equals(sharedEngine.soundEffects, effectVoice.group);
		Assert.equals(4, sharedEngine.voiceCount);
		Assert.equals(4, backend.createdHandles.length);

		SoundMixer.pauseAll(SoundMixer.music);
		Assert.equals(0, backend.createdHandles[0].pauseCount);
		Assert.equals(1, backend.createdHandles[1].pauseCount);
		Assert.equals(1, backend.createdHandles[2].pauseCount);
		Assert.equals(0, backend.createdHandles[3].pauseCount);
		Assert.isTrue(defaultVoice.isPlaying);
		Assert.isFalse(musicVoice.isPlaying);
		Assert.isFalse(customVoice.isPlaying);
		Assert.isTrue(effectVoice.isPlaying);

		SoundMixer.resumeAll(SoundMixer.music);
		Assert.equals(0, backend.createdHandles[0].resumeCount);
		Assert.equals(1, backend.createdHandles[1].resumeCount);
		Assert.equals(1, backend.createdHandles[2].resumeCount);
		Assert.equals(0, backend.createdHandles[3].resumeCount);
		Assert.isTrue(musicVoice.isPlaying);
		Assert.isTrue(customVoice.isPlaying);

		SoundMixer.stopAll(SoundMixer.music);
		Assert.equals(0, backend.createdHandles[0].stopCount);
		Assert.equals(1, backend.createdHandles[1].stopCount);
		Assert.equals(1, backend.createdHandles[2].stopCount);
		Assert.equals(0, backend.createdHandles[3].stopCount);
		Assert.equals(2, sharedEngine.voiceCount);

		SoundMixer.stopAll();
		Assert.equals(1, backend.createdHandles[0].stopCount);
		Assert.equals(1, backend.createdHandles[3].stopCount);
		Assert.equals(0, sharedEngine.voiceCount);
	}

	private static function loadSharedSound(path:String):Sound
	{
		var loaded:Sound = null;
		Sound.load(path, function(sound:Sound):Void
		{
			loaded = sound;
		}, null, SoundMixer.master.engine);
		Assert.notNull(loaded);
		return loaded;
	}
}

private class MixerFakePlaybackBackend implements AudioBackend
{
	public var clipData(default, null):AudioClipData;
	public var createdHandles:Array<MixerFakeVoiceHandle> = [];

	public function new()
	{
		clipData = new AudioClipData("shared-native", 2.5, 48000, 2, 16, "assets/music/theme.ogg", false);
	}

	public function createVoice(data:AudioClipData, options:PlaybackOptions, onComplete:Void->Void):AudioVoiceHandle
	{
		var handle = new MixerFakeVoiceHandle(options.startTime, onComplete);
		createdHandles.push(handle);
		return handle;
	}

	public function disposeClip(data:AudioClipData):Void
	{
	}

	public function readFrames(data:AudioClipData, startFrame:Int, frameCount:Int, out:haxe.ds.Vector<Float>):Int
	{
		return 0;
	}

	public function loadClip(path:String, onComplete:AudioClipData->Void, onError:Dynamic->Void):Void
	{
		if (path == clipData.sourcePath) onComplete(clipData);
		else onError("Unknown shared clip: " + path);
	}

	public function streamClip(path:String, onComplete:AudioClipData->Void, onError:Dynamic->Void):Void
	{
		loadClip(path, onComplete, onError);
	}

	public function setDistanceModel(value:AudioDistanceModel):Void {}
	public function setDopplerFactor(value:Float):Void {}
	public function setListener(listener:gx.audio.AudioListener):Void {}
	public function setSpeedOfSound(value:Float):Void {}

	public function startTogether(start:Void->Void):Void
	{
		start();
	}
}

private class MixerFakeVoiceHandle implements AudioVoiceHandle
{
	public var pauseCount:Int = 0;
	public var resumeCount:Int = 0;
	public var stopCount:Int = 0;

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

	public function dispose():Void {}
	public function pause():Void { pauseCount++; }
	public function resume():Void { resumeCount++; }
	public function setPan(value:Float):Void {}
	public function setSpatial(enabled:Bool, x:Float, y:Float, z:Float, referenceDistance:Float, rolloffFactor:Float, maxDistance:Float):Void {}
	public function stop():Void { stopCount++; }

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
