package gx.rendering;

import lime.utils.Float32Array;
import gx.errors.ArgumentError;
import gx.math.Rectangle;

/**
 * Resizable CPU vertex buffer in Graphaxe's standard float layout.
 */
class VertexData
{
	/** Number of floats stored per vertex in the standard layout. */
	public static inline var ELEMENTS_PER_VERTEX:Int = 8;

	/** Vertex format descriptor. */
	public var format(default, null):VertexDataFormat;
	/** Number of active vertices. */
	public var numVertices(default, null):Int;
	/** Raw vertex storage. */
	public var rawData(default, null):Float32Array;
	@:allow(gxe.rendering.Basic3DRenderer)
	private var _revision:Int = 1;

	/**
	 * Creates vertex data.
	 *
	 * @param numVertices Initial active vertex count.
	 * @param format Vertex format descriptor.
	 */
	public function new(numVertices:Int = 0, ?format:VertexDataFormat)
	{
		this.format = format != null ? format : VertexDataFormat.STANDARD;
		setNumVertices(numVertices);
	}

	/** @return Deep copy of the vertex data. */
	public function clone():VertexData
	{
		var clone = new VertexData(numVertices, format);
		var floatCount = numVertices * format.stride;
		for (index in 0...floatCount)
		{
			clone.rawData[index] = rawData[index];
		}
		return clone;
	}

	/**
	 * Measures the local bounds covered by the active vertex positions.
	 *
	 * @param out Optional destination rectangle.
	 * @return Measured bounds.
	 */
	public function measureBounds(?out:Rectangle):Rectangle
	{
		if (out == null) out = new Rectangle();
		if (numVertices == 0) return out.setTo(0.0, 0.0, 0.0, 0.0);

		var position = format.requireAttribute(VertexDataFormat.ATTRIBUTE_POSITION);
		if (position.size < 2) throw new ArgumentError("VertexData position attribute must contain at least two floats.");

		var stride = format.stride;
		var base = position.offset;
		var minX = rawData[base];
		var minY = rawData[base + 1];
		var maxX = minX;
		var maxY = minY;

		for (vertexID in 1...numVertices)
		{
			base = vertexID * stride + position.offset;
			var x = rawData[base];
			var y = rawData[base + 1];
			if (x < minX) minX = x;
			if (y < minY) minY = y;
			if (x > maxX) maxX = x;
			if (y > maxY) maxY = y;
		}

		return out.setTo(minX, minY, maxX - minX, maxY - minY);
	}

	/**
	 * Sets the active vertex count.
	 *
	 * @param value New active vertex count.
	 */
	public function setNumVertices(value:Int):Void
	{
		if (value < 0) value = 0;
		if (value == numVertices && rawData != null) return;
		ensureCapacity(value);
		numVertices = value;
		_revision++;
	}

	@:allow(gxe.display3d.Mesh3D)
	private inline function __markChanged():Void
	{
		_revision++;
	}

	/**
	 * Ensures raw storage can hold at least the requested number of vertices.
	 *
	 * @param requiredVertices Required capacity.
	 */
	public function ensureCapacity(requiredVertices:Int):Void
	{
		if (requiredVertices < 0) requiredVertices = 0;

		var requiredFloats = requiredVertices * format.stride;
		if (rawData == null)
		{
			rawData = new Float32Array(requiredFloats);
			return;
		}

		if (requiredFloats <= rawData.length) return;

		var previous = rawData;
		var expandedLength = expandCapacity(previous.length, requiredFloats);
		rawData = new Float32Array(expandedLength);

		for (index in 0...previous.length)
		{
			rawData[index] = previous[index];
		}
	}

	/** @return Alpha component at a vertex. */
	public inline function getAlpha(vertexID:Int):Float
	{
		var color = format.requireAttribute(VertexDataFormat.ATTRIBUTE_COLOR);
		if (color.size < 4) throw new ArgumentError("VertexData color attribute must contain RGBA floats.");
		return rawData[getVertexOffset(vertexID) + color.offset + 3];
	}

	/** @return Raw float offset for the vertex. */
	public inline function getIndexOffset(vertexID:Int):Int
	{
		return vertexID * format.stride;
	}

	/** @return Raw float offset for the vertex. */
	public inline function getVertexOffset(vertexID:Int):Int
	{
		return vertexID * format.stride;
	}

	/**
	 * Copies all active vertices into another vertex buffer.
	 *
	 * @param target Destination vertex data.
	 * @param targetVertexID First destination vertex.
	 */
	public function copyTo(target:VertexData, targetVertexID:Int = 0):Void
	{
		if (target == null) return;
		if (!format.matches(target.format))
		{
			throw new ArgumentError("VertexData.copyTo() requires matching vertex formats.");
		}

		var stride = format.stride;
		var targetOffset = targetVertexID * stride;
		var floatCount = numVertices * stride;
		var requiredVertices = targetVertexID + numVertices;
		if (target.numVertices < requiredVertices)
		{
			target.setNumVertices(requiredVertices);
		}

		for (index in 0...floatCount)
		{
			target.rawData[targetOffset + index] = rawData[index];
		}
	}

	/**
	 * Writes the vertex alpha component.
	 *
	 * @param vertexID Vertex to update.
	 * @param value Alpha component from `0.0` to `1.0`.
	 */
	public inline function setAlpha(vertexID:Int, value:Float):Void
	{
		var color = format.requireAttribute(VertexDataFormat.ATTRIBUTE_COLOR);
		if (color.size < 4) throw new ArgumentError("VertexData color attribute must contain RGBA floats.");
		rawData[getVertexOffset(vertexID) + color.offset + 3] = value;
	}

	/**
	 * Writes the vertex RGB color.
	 *
	 * @param vertexID Vertex to update.
	 * @param value Color in `0xRRGGBB` form.
	 */
	public inline function setColor(vertexID:Int, value:Int):Void
	{
		var color = format.requireAttribute(VertexDataFormat.ATTRIBUTE_COLOR);
		if (color.size < 3) throw new ArgumentError("VertexData color attribute must contain at least RGB floats.");
		var offset = getVertexOffset(vertexID) + color.offset;
		rawData[offset] = ((value >> 16) & 0xFF) / 255.0;
		rawData[offset + 1] = ((value >> 8) & 0xFF) / 255.0;
		rawData[offset + 2] = (value & 0xFF) / 255.0;
	}

	/**
	 * Writes the vertex position.
	 *
	 * @param vertexID Vertex to update.
	 * @param x Local x-position.
	 * @param y Local y-position.
	 */
	public inline function setPosition(vertexID:Int, x:Float, y:Float):Void
	{
		var position = format.requireAttribute(VertexDataFormat.ATTRIBUTE_POSITION);
		if (position.size < 2) throw new ArgumentError("VertexData position attribute must contain at least two floats.");
		var offset = getVertexOffset(vertexID) + position.offset;
		rawData[offset] = x;
		rawData[offset + 1] = y;
	}

	/**
	 * Writes the vertex UV coordinates.
	 *
	 * @param vertexID Vertex to update.
	 * @param u U coordinate.
	 * @param v V coordinate.
	 */
	public inline function setTexCoords(vertexID:Int, u:Float, v:Float):Void
	{
		var texCoords = format.requireAttribute(VertexDataFormat.ATTRIBUTE_TEX_COORDS);
		if (texCoords.size < 2) throw new ArgumentError("VertexData texCoords attribute must contain at least two floats.");
		var offset = getVertexOffset(vertexID) + texCoords.offset;
		rawData[offset] = u;
		rawData[offset + 1] = v;
	}

	/** Writes a raw float at an attribute-relative offset. */
	public inline function setFloat(vertexID:Int, offset:Int, value:Float):Void
	{
		rawData[getVertexOffset(vertexID) + offset] = value;
	}

	/** Writes two raw floats at an attribute-relative offset. */
	public inline function setFloat2(vertexID:Int, offset:Int, x:Float, y:Float):Void
	{
		var base = getVertexOffset(vertexID) + offset;
		rawData[base] = x;
		rawData[base + 1] = y;
	}

	/** Writes three raw floats at an attribute-relative offset. */
	public inline function setFloat3(vertexID:Int, offset:Int, x:Float, y:Float, z:Float):Void
	{
		var base = getVertexOffset(vertexID) + offset;
		rawData[base] = x;
		rawData[base + 1] = y;
		rawData[base + 2] = z;
	}

	/** Writes four raw floats at an attribute-relative offset. */
	public inline function setFloat4(vertexID:Int, offset:Int, x:Float, y:Float, z:Float, w:Float):Void
	{
		var base = getVertexOffset(vertexID) + offset;
		rawData[base] = x;
		rawData[base + 1] = y;
		rawData[base + 2] = z;
		rawData[base + 3] = w;
	}

	private function expandCapacity(current:Int, required:Int):Int
	{
		var capacity = current > 0 ? current : format.stride;
		while (capacity < required)
		{
			capacity <<= 1;
		}

		return capacity;
	}
}
