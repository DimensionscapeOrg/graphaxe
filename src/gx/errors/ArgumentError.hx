package gx.errors;

/**
 * Thrown when a public API receives an invalid argument value.
 */
class ArgumentError extends GraphaxeError
{
	/**
	 * Creates a new argument error.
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
