package gx.errors;

/**
 * Thrown when an operation is invalid for the object's current state.
 */
class StateError extends GraphaxeError
{
	/**
	 * Creates a new state error.
	 *
	 * @param message Human-readable failure message.
	 * @param previous Optional previous error for chaining.
	 * @param native Optional native/platform error object.
	 */
	public function new(message:String, ?previous:Dynamic, ?native:Any)
	{
		super(message, previous, native);
	}
}
