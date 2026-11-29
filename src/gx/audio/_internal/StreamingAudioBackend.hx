package gx.audio._internal;

/** A backend that can play PCM the application pushes while it runs (`AudioStream`). */
@:dox(hide)
interface StreamingAudioBackend
{
	/**
	 * Makes a stopped, empty stream.
	 *
	 * @param channels 1 (mono) or 2 (interleaved stereo); samples are signed 16-bit little-endian.
	 * @param capacity The most frames that may wait to play.
	 */
	function createStream(sampleRate:Int, channels:Int, capacity:Int):AudioStreamHandle;
}
