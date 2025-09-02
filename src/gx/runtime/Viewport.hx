package gx.runtime;

/**
 * Describes the native viewport Graphaxe renders into.
 */
class Viewport
{
	/** Native x-position of the viewport inside the host surface. */
	public var x:Int;

	/** Native y-position of the viewport inside the host surface. */
	public var y:Int;

	/** Native viewport width in physical pixels. */
	public var width:Int;

	/** Native viewport height in physical pixels. */
	public var height:Int;

	/** Device pixel ratio used to derive the logical stage size from the native viewport. */
	public var pixelRatio:Float;

	/**
	 * Creates a viewport snapshot.
	 *
	 * @param x Native x-position of the viewport.
	 * @param y Native y-position of the viewport.
	 * @param width Native viewport width in physical pixels.
	 * @param height Native viewport height in physical pixels.
	 * @param pixelRatio Device pixel ratio for the viewport.
	 */
	public function new(x:Int = 0, y:Int = 0, width:Int = 0, height:Int = 0, pixelRatio:Float = 1.0)
	{
		this.x = x;
		this.y = y;
		this.width = width;
		this.height = height;
		this.pixelRatio = pixelRatio;
	}

	/**
	 * Overwrites the viewport values in-place.
	 *
	 * @param x Native x-position of the viewport.
	 * @param y Native y-position of the viewport.
	 * @param width Native viewport width in physical pixels.
	 * @param height Native viewport height in physical pixels.
	 * @param pixelRatio Device pixel ratio for the viewport.
	 * @return This viewport for chaining.
	 */
	public inline function setTo(x:Int, y:Int, width:Int, height:Int, pixelRatio:Float = 1.0):Viewport
	{
		this.x = x;
		this.y = y;
		this.width = width;
		this.height = height;
		this.pixelRatio = pixelRatio;
		return this;
	}

	/**
	 * Copies the values from another viewport.
	 *
	 * @param other The source viewport. `null` resets this viewport to zero size and a pixel ratio of `1.0`.
	 * @return This viewport for chaining.
	 */
	public inline function copyFrom(other:Viewport):Viewport
	{
		if (other == null) return setTo(0, 0, 0, 0, 1.0);
		return setTo(other.x, other.y, other.width, other.height, other.pixelRatio);
	}

	/**
	 * Creates a copy of this viewport.
	 *
	 * @param out Optional target viewport to reuse.
	 * @return A viewport containing the same values.
	 */
	public inline function clone(?out:Viewport):Viewport
	{
		if (out == null) out = new Viewport();
		return out.copyFrom(this);
	}
}
