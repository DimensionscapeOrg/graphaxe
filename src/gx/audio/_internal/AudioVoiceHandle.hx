package gx.audio._internal;

@:dox(hide)
interface AudioVoiceHandle
{
	var gain(get, set):Float;
	/** Loops left to play, `-1` for ever: counted down as they are played. */
	var loops(get, set):Int;
	var pitch(get, set):Float;
	var position(get, set):Float;

	function dispose():Void;
	function pause():Void;
	function resume():Void;
	function setPan(value:Float):Void;
	function setSpatial(enabled:Bool, x:Float, y:Float, z:Float, referenceDistance:Float, rolloffFactor:Float, maxDistance:Float):Void;
	function stop():Void;
}
