package gx.errors;

/**
 * Thrown when rendering setup or execution fails.
 */
class RenderError extends GraphaxeError
{
	/**
	 * Creates a new render error.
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
