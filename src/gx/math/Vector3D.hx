package gx.math;

/**
 * Mutable 3D vector value object with an optional `w` component.
 */
class Vector3D
{
	/** X component. */
	public var x:Float;
	/** Y component. */
	public var y:Float;
	/** Z component. */
	public var z:Float;
	/** W component, often used for homogeneous coordinates. */
	public var w:Float;

	/**
	 * Creates a new vector.
	 *
	 * @param x Initial x component.
	 * @param y Initial y component.
	 * @param z Initial z component.
	 * @param w Initial w component.
	 */
	public function new(x:Float = 0.0, y:Float = 0.0, z:Float = 0.0, w:Float = 0.0)
	{
		this.x = x;
		this.y = y;
		this.z = z;
		this.w = w;
	}

	/**
	 * Sets all components at once.
	 *
	 * @param x New x component.
	 * @param y New y component.
	 * @param z New z component.
	 * @param w New w component.
	 * @return This vector for chaining.
	 */
	public function setTo(x:Float, y:Float, z:Float, w:Float = 0.0):Vector3D
	{
		this.x = x;
		this.y = y;
		this.z = z;
		this.w = w;
		return this;
	}

	/**
	 * Copies components from another vector.
	 *
	 * @param other The vector to copy from.
	 * @return This vector for chaining.
	 */
	public function copyFrom(other:Vector3D):Vector3D
	{
		return setTo(other.x, other.y, other.z, other.w);
	}

	/** Returns a copy of this vector. */
	public function clone():Vector3D
	{
		return new Vector3D(x, y, z, w);
	}
}
