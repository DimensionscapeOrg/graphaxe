package gx.audio;

/**
 * Fluent configuration object for creating {@link AudioVoice} instances.
 */
class PlaybackOptions
{
	private static var pool:Array<PlaybackOptions> = [];

	/** Target mixer group, or `null` to use the engine default. */
	public var group:AudioGroup = null;
	/** Alias for `volume`. */
	public var gain(get, set):Float;
	/** Number of extra plays after the first one. Use `-1` for infinite looping. */
	public var loops(get, set):Int;
	/** Maximum distance used for spatial attenuation. */
	public var maxDistance:Float = 10000.0;
	/** Stereo pan from `-1` (left) to `1` (right). */
	public var pan:Float = 0.0;
	/** Playback pitch multiplier. */
	public var pitch:Float = 1.0;
	/** Distance at which volume starts falling off for spatial playback. */
	public var referenceDistance:Float = 1.0;
	/** Rolloff multiplier used by spatial attenuation. */
	public var rolloffFactor:Float = 1.0;
	/** Whether playback should use 3D spatial positioning. */
	public var spatial:Bool = false;
	/** Start offset in seconds. */
	public var startTime:Float = 0.0;
	/**
	 * Start of the part of the sound to play, in seconds; used when `rangeEnd` is after it. Playback ends, or loops back
	 * to `rangeStart`, at `rangeEnd`. Positions stay in the whole sound's time.
	 */
	public var rangeStart:Float = 0.0;
	/** End of the part of the sound to play, in seconds, or `0` to play to the end. */
	public var rangeEnd:Float = 0.0;
	/** Volume multiplier. */
	public var volume:Float = 1.0;
	/** Spatial X coordinate. */
	public var x:Float = 0.0;
	/** Spatial Y coordinate. */
	public var y:Float = 0.0;
	/** Spatial Z coordinate. */
	public var z:Float = 0.0;

	private var loopsValue:Int = 0;

	/** Creates a new playback options object. */
	public function new()
	{
	}

	@:noCompletion @:dox(hide)
	public static function __acquire():PlaybackOptions
	{
		var options = pool.pop();
		if (options == null) options = new PlaybackOptions();
		return options.reset();
	}

	/** Copies volume and pan from a sound transform. */
	public function applyTransform(transform:SoundTransform):PlaybackOptions
	{
		if (transform == null) return this;
		volume = transform.volume;
		pan = transform.pan;
		return this;
	}

	/** Enables spatial playback and assigns a 3D position. */
	public function at(x:Float, y:Float = 0.0, z:Float = 0.0):PlaybackOptions
	{
		spatial = true;
		this.x = x;
		this.y = y;
		this.z = z;
		return this;
	}

	/** Sets the playback start offset in seconds. */
	public function from(startTime:Float):PlaybackOptions
	{
		this.startTime = startTime;
		return this;
	}

	/**
	 * Plays only `start` to `end` seconds of the sound, starting at `start`: loops repeat that range. Positions stay in
	 * the whole sound's time.
	 */
	public function withRange(start:Float, end:Float):PlaybackOptions
	{
		rangeStart = start > 0.0 ? start : 0.0;
		rangeEnd = end;
		startTime = rangeStart;
		return this;
	}

	/** Assigns the playback group. */
	public function inGroup(group:AudioGroup):PlaybackOptions
	{
		this.group = group;
		return this;
	}

	/** Sets the loop count. */
	public function withLoops(loops:Int):PlaybackOptions
	{
		this.loops = loops;
		return this;
	}

	/** Sets the stereo pan. */
	public function withPan(pan:Float):PlaybackOptions
	{
		this.pan = pan;
		return this;
	}

	/** Sets the pitch multiplier. */
	public function withPitch(pitch:Float):PlaybackOptions
	{
		this.pitch = pitch;
		return this;
	}

	/** Sets the volume multiplier. */
	public function withVolume(volume:Float):PlaybackOptions
	{
		this.volume = volume;
		return this;
	}

	/** Sets the gain alias for volume. */
	public function withGain(gain:Float):PlaybackOptions
	{
		this.gain = gain;
		return this;
	}

	/** Returns a deep copy of these options. */
	public function clone():PlaybackOptions
	{
		return new PlaybackOptions().copyFrom(this);
	}

	/** Copies all option values from another instance. */
	public function copyFrom(other:PlaybackOptions):PlaybackOptions
	{
		if (other == null) return reset();
		group = other.group;
		loops = other.loopsValue;
		maxDistance = other.maxDistance;
		pan = other.pan;
		pitch = other.pitch;
		referenceDistance = other.referenceDistance;
		rolloffFactor = other.rolloffFactor;
		spatial = other.spatial;
		startTime = other.startTime;
		rangeStart = other.rangeStart;
		rangeEnd = other.rangeEnd;
		volume = other.volume;
		x = other.x;
		y = other.y;
		z = other.z;
		return this;
	}

	/** Restores the default playback settings. */
	public function reset():PlaybackOptions
	{
		group = null;
		loopsValue = 0;
		maxDistance = 10000.0;
		pan = 0.0;
		pitch = 1.0;
		referenceDistance = 1.0;
		rolloffFactor = 1.0;
		spatial = false;
		startTime = 0.0;
		rangeStart = 0.0;
		rangeEnd = 0.0;
		volume = 1.0;
		x = 0.0;
		y = 0.0;
		z = 0.0;
		return this;
	}

	@:noCompletion @:dox(hide)
	public function __recycle():Void
	{
		reset();
		pool.push(this);
	}

	function get_gain():Float
	{
		return volume;
	}

	function get_loops():Int
	{
		return loopsValue;
	}

	function set_loops(value:Int):Int
	{
		if (value < -1) value = -1;
		return loopsValue = value;
	}

	function set_gain(value:Float):Float
	{
		volume = value;
		return volume;
	}
}
