package gx.audio;

/**
 * Basic stereo playback transform.
 */
class SoundTransform
{
	/** Output volume multiplier. */
	public var volume:Float;
	/** Stereo pan from `-1` (left) to `1` (right). */
	public var pan:Float;

	/**
	 * Creates a new sound transform.
	 *
	 * @param volume Initial volume multiplier.
	 * @param pan Initial stereo pan.
	 */
	public function new(volume:Float = 1.0, pan:Float = 0.0)
	{
		this.volume = volume;
		this.pan = pan;
	}

	/** Returns a copy of this transform. */
	public function clone():SoundTransform
	{
		return new SoundTransform(volume, pan);
	}
}
