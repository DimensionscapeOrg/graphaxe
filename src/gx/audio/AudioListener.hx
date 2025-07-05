package gx.audio;

/**
 * Global listener used for spatial audio calculations.
 */
class AudioListener
{
	/** Forward vector X component. */
	public var forwardX(default, null):Float = 0.0;
	/** Forward vector Y component. */
	public var forwardY(default, null):Float = 0.0;
	/** Forward vector Z component. */
	public var forwardZ(default, null):Float = -1.0;
	/** Up vector X component. */
	public var upX(default, null):Float = 0.0;
	/** Up vector Y component. */
	public var upY(default, null):Float = 1.0;
	/** Up vector Z component. */
	public var upZ(default, null):Float = 0.0;
	/** Listener position X coordinate. */
	public var x(default, null):Float = 0.0;
	/** Listener position Y coordinate. */
	public var y(default, null):Float = 0.0;
	/** Listener position Z coordinate. */
	public var z(default, null):Float = 0.0;

	private var engine:AudioEngine;

	@:allow(gx.audio.AudioEngine)
	private function new(engine:AudioEngine)
	{
		this.engine = engine;
	}

	/**
	 * Updates the listener orientation vectors.
	 */
	public function setOrientation(forwardX:Float, forwardY:Float, forwardZ:Float, upX:Float = 0.0, upY:Float = 1.0, upZ:Float = 0.0):Void
	{
		this.forwardX = forwardX;
		this.forwardY = forwardY;
		this.forwardZ = forwardZ;
		this.upX = upX;
		this.upY = upY;
		this.upZ = upZ;
		engine.__notifyListenerChanged();
	}

	/**
	 * Updates the listener position.
	 */
	public function setTo(x:Float, y:Float, z:Float = 0.0):Void
	{
		this.x = x;
		this.y = y;
		this.z = z;
		engine.__notifyListenerChanged();
	}
}
