package gx.errors;

/**
 * Thrown when a numeric or index argument falls outside the accepted range.
 */
class RangeError extends ArgumentError {
	/**
	 * Creates a new range error.
	 *
	 * @param message Human-readable failure message.
	 * @param previous Optional previous error for chaining.
	 * @param native Optional native/platform error object.
	 */
	public function new(message:String = "", ?previous:Dynamic, ?native:Any) {
		super(message, previous, native);
	}
}
