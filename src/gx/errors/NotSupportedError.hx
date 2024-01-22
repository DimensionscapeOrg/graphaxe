package gx.errors;

/**
 * Thrown when a feature is unavailable on the current target or backend.
 */
class NotSupportedError extends GraphaxeError
{
	/**
	 * Creates a new unsupported-operation error.
	 *
	 * @param message Human-readable failure message.
	 */
	public function new(message:String)
	{
		super(message);
	}
}
