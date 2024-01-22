package gx.errors;

/**
 * Base exception type used by Graphaxe public APIs.
 */
class GraphaxeError extends haxe.Exception
{
	/**
	 * Normalizes any thrown value to a `haxe.Exception`.
	 *
	 * @param error The thrown value to wrap.
	 * @return The original exception when already typed, otherwise a new `GraphaxeError`.
	 */
	public static function from(error:Dynamic):haxe.Exception
	{
		return Std.isOfType(error, haxe.Exception) ? cast error : new GraphaxeError(Std.string(error), null, error);
	}

	/**
	 * Creates a new framework exception.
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
