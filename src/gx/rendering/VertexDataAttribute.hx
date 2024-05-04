package gx.rendering;

/**
 * Single named attribute within a vertex format.
 */
class VertexDataAttribute
{
	/** Attribute name such as `position` or `color`. */
	public var name(default, null):String;
	/** Offset, in floats, from the start of each vertex. */
	public var offset(default, null):Int;
	/** Attribute size, in floats. */
	public var size(default, null):Int;

	/**
	 * Creates a vertex-format attribute descriptor.
	 *
	 * @param name Attribute name.
	 * @param offset Offset in floats from the start of each vertex.
	 * @param size Attribute size in floats.
	 */
	public function new(name:String, offset:Int, size:Int)
	{
		this.name = name;
		this.offset = offset;
		this.size = size;
	}

	/** @return GLSL attribute identifier for this vertex field. */
	public inline function getShaderAttributeName():String
	{
		return switch (name)
		{
			case VertexDataFormat.ATTRIBUTE_POSITION: "a_position";
			case VertexDataFormat.ATTRIBUTE_TEX_COORDS: "a_texCoord";
			case VertexDataFormat.ATTRIBUTE_COLOR: "a_color";
			default: "a_" + name;
		};
	}
}
