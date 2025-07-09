package gx.audio;

/**
 * Common playback surface shared by loaded sounds and compatible adapters.
 */
interface ISound
{
	/** Duration in seconds. */
	var length(get, never):Float;
	/**
	 * Starts playback.
	 *
	 * @param startTime Start offset in seconds.
	 * @param loops Number of extra plays after the first one. Use `-1` for infinite looping.
	 * @param transform Optional initial volume and pan.
	 * @return A channel representing the playback instance, or `null` if playback could not start.
	 */
	function play(startTime:Float = 0.0, loops:Int = 0, ?transform:SoundTransform):SoundChannel;
	/** Releases any native resources held by the sound. */
	function dispose():Void;
}
