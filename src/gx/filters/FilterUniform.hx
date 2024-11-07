package gx.filters;

/**
 * Named uniform payload passed to a fragment filter shader.
 */
class FilterUniform
{
	/** Uniform name in the shader. */
	public var name(default, null):String;
	/** Uniform value layout. */
	public var type(default, null):FilterUniformType;
	/** Packed float values sent to the shader. */
	public var values(default, null):Array<Float>;

	/**
	 * Creates a filter uniform binding.
	 */
	public function new(name:String, type:FilterUniformType, values:Array<Float>)
	{
		this.name = name;
		this.type = type;
		this.values = values.copy();
	}
}
