package cases.audio;

import gx.audio.AudioDistanceModel;
import gx.audio.AudioEngine;
import gx.audio.AudioGroup;
import gx.audio.AudioListener;
import gx.audio.PlaybackOptions;
import gx.audio._internal.AudioBackend;
import gx.audio._internal.AudioClipData;
import gx.audio._internal.AudioVoiceHandle;
import utest.Assert;
import utest.Test;

class AudioGraphTest extends Test
{
	public function testAudioEngineClampsBackendFacingStateAndSeedsListener():Void
	{
		var backend = new FakeAudioBackend();
		var engine = new AudioEngine(backend);

		Assert.equals(1, backend.listenerUpdateCount);
		Assert.equals(AudioDistanceModel.INVERSE_CLAMPED, backend.lastDistanceModel);
		Assert.floatEquals(1.0, backend.lastDopplerFactor);
		Assert.floatEquals(343.3, backend.lastSpeedOfSound);
		Assert.equals(engine.listener, backend.lastListener);

		engine.distanceModel = null;
		engine.dopplerFactor = -5.0;
		engine.speedOfSound = 0.0;
		engine.volume = 0.4;
		engine.muted = true;

		Assert.equals(AudioDistanceModel.INVERSE_CLAMPED, engine.distanceModel);
		Assert.equals(AudioDistanceModel.INVERSE_CLAMPED, backend.lastDistanceModel);
		Assert.floatEquals(0.0, engine.dopplerFactor);
		Assert.floatEquals(0.0, backend.lastDopplerFactor);
		Assert.floatEquals(343.3, engine.speedOfSound);
		Assert.floatEquals(343.3, backend.lastSpeedOfSound);
		Assert.floatEquals(0.4, engine.volume);
		Assert.floatEquals(0.4, engine.master.volume);
		Assert.isTrue(engine.muted);
		Assert.isTrue(engine.master.muted);

		engine.dispose();
	}

	public function testAudioListenerAndGroupHierarchyPropagateState():Void
	{
		var backend = new FakeAudioBackend();
		var engine = new AudioEngine(backend);
		var listener = engine.listener;
		var parent = engine.music;
		var child = parent.createGroup("dialogue");

		Assert.floatEquals(0.0, listener.x);
		Assert.floatEquals(0.0, listener.y);
		Assert.floatEquals(0.0, listener.z);
		Assert.floatEquals(0.0, listener.forwardX);
		Assert.floatEquals(0.0, listener.forwardY);
		Assert.floatEquals(-1.0, listener.forwardZ);
		Assert.floatEquals(0.0, listener.upX);
		Assert.floatEquals(1.0, listener.upY);
		Assert.floatEquals(0.0, listener.upZ);

		listener.setOrientation(1.0, 2.0, 3.0, 4.0, 5.0, 6.0);
		listener.setTo(7.0, 8.0, 9.0);

		Assert.equals(3, backend.listenerUpdateCount);
		Assert.equals(listener, backend.lastListener);
		Assert.floatEquals(1.0, listener.forwardX);
		Assert.floatEquals(2.0, listener.forwardY);
		Assert.floatEquals(3.0, listener.forwardZ);
		Assert.floatEquals(4.0, listener.upX);
		Assert.floatEquals(5.0, listener.upY);
		Assert.floatEquals(6.0, listener.upZ);
		Assert.floatEquals(7.0, listener.x);
		Assert.floatEquals(8.0, listener.y);
		Assert.floatEquals(9.0, listener.z);

		Assert.equals("dialogue", child.name);
		Assert.equals(parent, child.parent);
		Assert.equals(engine, child.engine);
		Assert.equals(engine.master, parent.parent);
		Assert.isNull(engine.master.parent);
		Assert.floatEquals(1.0, child.volume);
		Assert.floatEquals(1.0, child.gain);
		Assert.floatEquals(1.0, child.effectiveVolume);

		parent.volume = 0.5;
		Assert.floatEquals(0.5, child.effectiveVolume);

		child.volume = 0.8;
		Assert.floatEquals(0.8, child.gain);
		Assert.floatEquals(0.4, child.effectiveVolume);

		child.gain = 0.25;
		Assert.floatEquals(0.25, child.volume);
		Assert.floatEquals(0.125, child.effectiveVolume);

		parent.muted = true;
		Assert.isTrue(parent.muted);
		Assert.floatEquals(0.0, child.effectiveVolume);

		parent.muted = false;
		engine.master.muted = true;
		Assert.floatEquals(0.0, child.effectiveVolume);

		engine.dispose();
	}
}

private class FakeAudioBackend implements AudioBackend
{
	public var lastDistanceModel:AudioDistanceModel = null;
	public var lastDopplerFactor:Float = Math.NaN;
	public var lastListener:AudioListener = null;
	public var lastSpeedOfSound:Float = Math.NaN;
	public var listenerUpdateCount:Int = 0;
	public function new()
	{
	}

	public function createVoice(data:AudioClipData, options:PlaybackOptions, onComplete:Void->Void):AudioVoiceHandle
	{
		return null;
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
		onError("Unexpected clip load in fake backend.");
	}

	public function streamClip(path:String, onComplete:AudioClipData->Void, onError:Dynamic->Void):Void
	{
		onError("Unexpected clip stream in fake backend.");
	}

	public function setDistanceModel(value:AudioDistanceModel):Void
	{
		lastDistanceModel = value;
	}

	public function setDopplerFactor(value:Float):Void
	{
		lastDopplerFactor = value;
	}

	public function setListener(listener:AudioListener):Void
	{
		lastListener = listener;
		listenerUpdateCount++;
	}

	public function setSpeedOfSound(value:Float):Void
	{
		lastSpeedOfSound = value;
	}

	public function startTogether(start:Void->Void):Void
	{
		start();
	}
}
