package gx.errors;

/**
 * Thrown when a requested key, id, or name cannot be resolved.
 */
class LookupError extends GraphaxeError
{
	/**
	 * Creates a new lookup error.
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
