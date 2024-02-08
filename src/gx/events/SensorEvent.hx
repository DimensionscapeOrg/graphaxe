package gx.events;

/**
 * Sensor update event for accelerometer-like device input.
 */
class SensorEvent extends Event
{
	/** Sensor update event type. */
	public static inline var UPDATE:EventType<SensorEvent> = "sensorUpdate";

	/** Host sensor identifier. */
	public var sensorId(default, null):Int;

	/** Sensor type name. */
	public var sensorType(default, null):String;

	/** X-axis sensor value. */
	public var x(default, null):Float;

	/** Y-axis sensor value. */
	public var y(default, null):Float;

	/** Z-axis sensor value. */
	public var z(default, null):Float;

	/**
	 * Creates a sensor event.
	 *
	 * @param sensorId Host sensor identifier.
	 * @param sensorType Sensor type name.
	 * @param x X-axis value.
	 * @param y Y-axis value.
	 * @param z Z-axis value.
	 */
	public function new(sensorId:Int, sensorType:String, x:Float, y:Float, z:Float)
	{
		super(UPDATE);
		this.sensorId = sensorId;
		this.sensorType = sensorType;
		this.x = x;
		this.y = y;
		this.z = z;
	}
}
