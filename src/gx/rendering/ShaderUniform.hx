package gx.rendering;

/**
 * Named uniform value bound by {@link ShaderMaterial}.
 */
class ShaderUniform
{
	/** Uniform name used in the shader. */
	public var name(default, null):String;
	/** Uniform value type. */
	public var type:ShaderUniformType;
	/** Raw float values written to the uniform. */
	public var values:Array<Float>;

	/**
	 * Creates a uniform descriptor.
	 *
	 * @param name Uniform name.
	 * @param type Uniform type.
	 * @param values Raw float values.
	 */
	public function new(name:String, type:ShaderUniformType, values:Array<Float>)
	{
		this.name = name;
		this.type = type;
		this.values = values != null ? values.copy() : [];
	}

	/** @return Deep copy of the uniform descriptor. */
	public function clone():ShaderUniform
	{
		return new ShaderUniform(name, type, values);
	}

	/** @return `true` when two uniforms match exactly for batching. */
	public function matches(other:ShaderUniform):Bool
	{
		if (other == null || other.name != name || other.type != type || other.values.length != values.length)
		{
			return false;
		}

		for (index in 0...values.length)
		{
			if (values[index] != other.values[index]) return false;
		}

		return true;
	}
}
