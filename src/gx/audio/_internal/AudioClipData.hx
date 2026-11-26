package gx.audio._internal;

@:dox(hide)
class AudioClipData
{
	public var bitsPerSample:Int;
	public var channels:Int;
	public var length:Float;
	public var nativeData:Dynamic;
	public var sampleRate:Int;
	#if (js && html5)
	/** The samples, which the browser decoded and plays from; null where they can't be had. */
	public var samples:js.html.audio.AudioBuffer;
	#end
	public var sourcePath:String;
	public var streaming:Bool;

	public function new(nativeData:Dynamic, length:Float, sampleRate:Int, channels:Int, bitsPerSample:Int, sourcePath:String, streaming:Bool)
	{
		this.nativeData = nativeData;
		this.length = length;
		this.sampleRate = sampleRate;
		this.channels = channels;
		this.bitsPerSample = bitsPerSample;
		this.sourcePath = sourcePath;
		this.streaming = streaming;
	}
}
