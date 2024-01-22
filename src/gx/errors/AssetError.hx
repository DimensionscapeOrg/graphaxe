package gx.errors;

/**
 * Thrown when an asset load, decode, or catalog operation fails.
 */
class AssetError extends GraphaxeError
{
	/**
	 * Creates a new asset error.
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
