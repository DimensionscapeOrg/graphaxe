package gx.audio._internal;

import haxe.io.Bytes;

/** A backend's playback of one `AudioStream`: a queue of 16-bit PCM frames played in order. */
@:dox(hide)
interface AudioStreamHandle
{
	var gain(get, set):Float;
	/** Frames held back before playback starts, or starts again after the queue ran dry. */
	var startThreshold(get, set):Int;

	function setPan(value:Float):Void;
	/** Queues up to `frames` frames from `samples` at `byteOffset`; returns how many fit under the capacity. */
	function push(samples:Bytes, frames:Int, byteOffset:Int):Int;
	/** Frames queued and not yet heard. */
	function queuedFrames():Int;
	/** Times playback ran out of frames since the handle was made. */
	function underruns():Int;
	/** Plays, now or as soon as `startThreshold` frames are queued. */
	function play():Void;
	/** Holds playback, keeping what is queued. */
	function pause():Void;
	/** Stops and drops everything queued. */
	function stop():Void;
	function dispose():Void;
}
