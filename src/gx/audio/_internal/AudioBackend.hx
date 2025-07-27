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
	function setDistanceModel(value:AudioDistanceModel):Void;
	function setDopplerFactor(value:Float):Void;
	function setListener(listener:AudioListener):Void;
	function setSpeedOfSound(value:Float):Void;
}
