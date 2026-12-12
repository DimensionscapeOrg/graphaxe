package cases.audio;

import gx.audio.AudioDistanceModel;
import gx.audio.AudioEngine;
import gx.audio.AudioListener;
import gx.audio.AudioVoice;
import gx.audio.PlaybackOptions;
import gx.audio.Sound;
import gx.audio._internal.AudioBackend;
import gx.audio._internal.AudioClipData;
import gx.audio._internal.AudioVoiceHandle;
import utest.Assert;
import utest.Test;

/** What a voice keeps while it plays: the loops it has left, and where it goes on after the device was lost. */
class AudioVoiceStateTest extends Test
{
	private var backend:LoopingBackend;
	private var engine:AudioEngine;

	public function setup():Void
	{
		backend = new LoopingBackend();
		engine = new AudioEngine(backend);
	}

	public function teardown():Void
	{
		engine.dispose();
	}

	public function testChangingAnythingElseKeepsTheLoopsLeft():Void
	{
		var voice = play(new PlaybackOptions().withLoops(3));
		var handle = backend.last;
		handle.loops = 1; // it has played two of them
		voice.volume = 0.5;
		voice.pan = -0.5;
		voice.pitch = 2.0;
		voice.x = 10.0;
		engine.listener.setTo(1.0, 2.0, 3.0);
		engine.soundEffects.volume = 0.25;
		engine.master.muted = true;
		Assert.equals(1, handle.loops);

		voice.loops = 5; // asked for, it is set
		Assert.equals(5, handle.loops);
		Assert.equals(5, voice.loops);
	}

	public function testALostDeviceLeavesTheLoopsAndTheirStartAsTheyWere():Void
	{
		var voice = play(new PlaybackOptions().withLoops(3).from(2.0));
		backend.last.loops = 1;
		backend.last.position = 100.0;
		loseTheDevice();

		Assert.equals(2, backend.handles.length);
		Assert.floatEquals(2.0, backend.last.startTime); // where a loop starts again
		Assert.floatEquals(100.0, backend.last.position); // where it goes on
		Assert.equals(1, backend.last.loops);
		Assert.equals(3, voice.loops);
		Assert.isTrue(voice.isPlaying);
	}

	public function testALostDeviceLeavesAnEndlessLoopEndless():Void
	{
		play(new PlaybackOptions().withLoops(-1));
		backend.last.position = 100.0;
		loseTheDevice();
		Assert.floatEquals(0.0, backend.last.startTime);
		Assert.floatEquals(100.0, backend.last.position);
		Assert.equals(-1, backend.last.loops);
	}

	public function testASharedEngineThatWasDisposedIsMadeAgain():Void
	{
		var previous:AudioEngine = @:privateAccess AudioEngine.sharedValue;
		@:privateAccess AudioEngine.sharedValue = engine;
		Assert.isTrue(AudioEngine.shared == engine);
		engine.dispose();
		var next = AudioEngine.shared;
		Assert.isFalse(next == engine);
		Assert.isFalse(@:privateAccess next.disposed);
		next.dispose();
		@:privateAccess AudioEngine.sharedValue = previous;
	}

	private function play(options:PlaybackOptions):AudioVoice
	{
		var loaded:Sound = null;
		engine.load("loop.ogg", sound -> loaded = sound);
		return engine.play(loaded, options);
	}

	private function loseTheDevice():Void
	{
		@:privateAccess engine.__prepareVoicesForDeviceRecovery();
		@:privateAccess engine.__restoreAfterDeviceRecovery();
	}
}

private class LoopingBackend implements AudioBackend
{
	public var handles:Array<LoopingHandle> = [];
	public var last(get, never):LoopingHandle;

	public function new() {}

	private function get_last():LoopingHandle
	{
		return handles[handles.length - 1];
	}

	public function createVoice(data:AudioClipData, options:PlaybackOptions, onComplete:Void->Void):AudioVoiceHandle
	{
		handles.push(new LoopingHandle(options.startTime, options.loops));
		return last;
	}

	public function loadClip(path:String, onComplete:AudioClipData->Void, onError:Dynamic->Void):Void
	{
		onComplete(new AudioClipData("native", 120.0, 48000, 2, 16, path, false));
	}

	public function streamClip(path:String, onComplete:AudioClipData->Void, onError:Dynamic->Void):Void
	{
		loadClip(path, onComplete, onError);
	}

	public function readFrames(data:AudioClipData, startFrame:Int, frameCount:Int, out:haxe.ds.Vector<Float>):Int
	{
		return 0;
	}

	public function startTogether(start:Void->Void):Void
	{
		start();
	}

	public function disposeClip(data:AudioClipData):Void {}
	public function setDistanceModel(value:AudioDistanceModel):Void {}
	public function setDopplerFactor(value:Float):Void {}
	public function setListener(listener:AudioListener):Void {}
	public function setSpeedOfSound(value:Float):Void {}
}

private class LoopingHandle implements AudioVoiceHandle
{
	public var gain(get, set):Float;
	public var loops(get, set):Int;
	public var pitch(get, set):Float;
	public var position(get, set):Float;
	public var startTime:Float;

	private var gainValue:Float = 1.0;
	private var loopsValue:Int;
	private var pitchValue:Float = 1.0;
	private var positionValue:Float;

	public function new(startTime:Float, loops:Int)
	{
		this.startTime = positionValue = startTime;
		loopsValue = loops;
	}

	public function dispose():Void {}
	public function pause():Void {}
	public function resume():Void {}
	public function stop():Void {}
	public function setPan(value:Float):Void {}
	public function setSpatial(enabled:Bool, x:Float, y:Float, z:Float, referenceDistance:Float, rolloffFactor:Float, maxDistance:Float):Void {}

	private function get_gain():Float return gainValue;
	private function set_gain(value:Float):Float return gainValue = value;
	private function get_loops():Int return loopsValue;
	private function set_loops(value:Int):Int return loopsValue = value;
	private function get_pitch():Float return pitchValue;
	private function set_pitch(value:Float):Float return pitchValue = value;
	private function get_position():Float return positionValue;
	private function set_position(value:Float):Float return positionValue = value;
}
