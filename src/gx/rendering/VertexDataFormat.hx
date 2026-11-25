package gx.rendering;

import gx.errors.LookupError;

/**
 * Describes the per-vertex attribute layout stored by {@link VertexData}.
 */
class VertexDataFormat
{
	public static inline var ATTRIBUTE_COLOR:String = "color";
	public static inline var ATTRIBUTE_NORMAL:String = "normal";
	public static inline var ATTRIBUTE_POSITION:String = "position";
	public static inline var ATTRIBUTE_TEX_COORDS:String = "texCoords";

	/** Standard Graphaxe quad format: position, UVs, and RGBA color. */
	public static var STANDARD(default, null) = new VertexDataFormat([
		new VertexDataAttribute(ATTRIBUTE_POSITION, 0, 2),
		new VertexDataAttribute(ATTRIBUTE_TEX_COORDS, 2, 2),
		new VertexDataAttribute(ATTRIBUTE_COLOR, 4, 4)
	], 8);

	/** Ordered attribute descriptors. */
	public var attributes(default, null):Array<VertexDataAttribute>;
	/** Stable cache signature used by batching and program compilation. */
	public var signature(default, null):String;
	/** Total vertex stride in floats. */
	public var stride(default, null):Int;

	/**
	 * Creates a vertex format.
	 *
	 * @param attributes Ordered attribute descriptors.
	 * @param stride Total stride in floats.
	 */
	public function new(attributes:Array<VertexDataAttribute>, stride:Int)
	{
		this.attributes = attributes.copy();
		this.stride = stride;
		signature = buildSignature(this.attributes, stride);
	}

	/** @return Convenience constructor for custom layouts. */
	public static function custom(attributes:Array<VertexDataAttribute>, stride:Int):VertexDataFormat
	{
		return new VertexDataFormat(attributes, stride);
	}

	/** @return Attribute descriptor by semantic name, or `null`. */
	public function getAttribute(name:String):VertexDataAttribute
	{
		for (attribute in attributes)
		{
			if (attribute != null && attribute.name == name) return attribute;
		}

		return null;
	}

	/** @return Whether this is the standard shared layout. */
	public function isStandard():Bool
	{
		return this == STANDARD || signature == STANDARD.signature;
	}

	/** @return `true` when both formats describe the same layout. */
	public function matches(other:VertexDataFormat):Bool
	{
		return other == this || (other != null && signature == other.signature);
	}

	/** @return Required attribute descriptor or throws when missing. */
	public function requireAttribute(name:String):VertexDataAttribute
	{
		var attribute = getAttribute(name);
		if (attribute == null)
		{
			throw new LookupError("VertexDataFormat is missing required attribute '" + name + "'.");
		}
		return attribute;
	}

	private static function buildSignature(attributes:Array<VertexDataAttribute>, stride:Int):String
	{
		var parts = [Std.string(stride)];
		if (attributes != null)
		{
			for (attribute in attributes)
			{
				if (attribute != null)
				{
					parts.push(attribute.name + ":" + attribute.offset + ":" + attribute.size);
				}
			}
		}
		return parts.join("|");
	}
}
