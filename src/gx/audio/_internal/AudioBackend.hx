package gx.audio._internal;

import gx.audio.AudioDistanceModel;
import gx.audio.AudioListener;
import gx.audio.PlaybackOptions;

@:dox(hide)
interface AudioBackend
{
	function createVoice(data:AudioClipData, options:PlaybackOptions, onComplete:Void->Void):AudioVoiceHandle;
	function disposeClip(data:AudioClipData):Void;
	function loadClip(path:String, onComplete:AudioClipData->Void, onError:Dynamic->Void):Void;
	/** Loads `path` for streamed playback where the backend can stream it, or fully decoded where it cannot. */
	function streamClip(path:String, onComplete:AudioClipData->Void, onError:Dynamic->Void):Void;
	/** Copies up to `frameCount` decoded frames from `startFrame` into `out` (see `Sound.readFrames`); returns the frames read. */
	function readFrames(data:AudioClipData, startFrame:Int, frameCount:Int, out:haxe.ds.Vector<Float>):Int;
	function setDistanceModel(value:AudioDistanceModel):Void;
	function setDopplerFactor(value:Float):Void;
	function setListener(listener:AudioListener):Void;
	function setSpeedOfSound(value:Float):Void;
	/** Runs `start`; every voice it plays or resumes begins in the same audio update where the backend can do that. */
	function startTogether(start:Void->Void):Void;
}
