package gx.rendering;

import lime.utils.UInt16Array;

/**
 * Resizable index buffer data stored on the CPU.
 */
class IndexData
{
	/**
	 * The most vertices that one draw can number. Indices have 16 bits, and the last number they can hold, 65535, isn't a vertex
	 * in WebGL 2: there it always means "begin again", and the triangle that uses it isn't drawn.
	 */
	public static inline final MAX_VERTICES:Int = 65535;
	/** The most quads that one draw can hold, at four vertices each. */
	public static inline final MAX_QUADS:Int = 16383;

	/** Number of active indices. */
	public var numIndices(default, null):Int;
	/** Raw index storage. */
	public var rawData(default, null):UInt16Array;
	@:allow(gxe.rendering.Basic3DRenderer)
	private var _revision:Int = 1;

	/**
	 * Creates index data.
	 *
	 * @param numIndices Initial active index count.
	 */
	public function new(numIndices:Int = 0)
	{
		setNumIndices(numIndices);
	}

	/** @return Deep copy of the index data. */
	public function clone():IndexData
	{
		var clone = new IndexData(numIndices);
		for (index in 0...numIndices)
		{
			clone.rawData[index] = rawData[index];
		}
		return clone;
	}

	/**
	 * Copies indices into another buffer.
	 *
	 * @param target Destination index data.
	 * @param targetIndexID First destination index.
	 * @param vertexOffset Vertex offset added to each copied index.
	 */
	public function copyTo(target:IndexData, targetIndexID:Int = 0, vertexOffset:Int = 0):Void
	{
		var requiredIndices = targetIndexID + numIndices;
		if (target.numIndices < requiredIndices)
		{
			target.setNumIndices(requiredIndices);
		}

		for (index in 0...numIndices)
		{
			target.rawData[targetIndexID + index] = rawData[index] + vertexOffset;
		}
	}

	/**
	 * Appends a triangle to the index list.
	 *
	 * @param i0 First vertex index.
	 * @param i1 Second vertex index.
	 * @param i2 Third vertex index.
	 */
	public function addTriangle(i0:Int, i1:Int, i2:Int):Void
	{
		var indexID = numIndices;
		setNumIndices(indexID + 3);
		rawData[indexID] = i0;
		rawData[indexID + 1] = i1;
		rawData[indexID + 2] = i2;
	}

	/** @return Index value at `indexID`. */
	public inline function getIndex(indexID:Int):Int
	{
		return rawData[indexID];
	}

	/**
	 * Sets the active index count.
	 *
	 * @param value New active index count.
	 */
	public function setNumIndices(value:Int):Void
	{
		if (value < 0) value = 0;
		if (value == numIndices && rawData != null) return;
		ensureCapacity(value);
		numIndices = value;
		_revision++;
	}

	@:allow(gxe.display3d.Mesh3D)
	private inline function __markChanged():Void
	{
		_revision++;
	}

	/**
	 * Ensures raw storage can hold at least the requested number of indices.
	 *
	 * @param requiredIndices Required capacity.
	 */
	public function ensureCapacity(requiredIndices:Int):Void
	{
		if (requiredIndices < 0) requiredIndices = 0;

		if (rawData == null)
		{
			rawData = new UInt16Array(requiredIndices);
			return;
		}

		if (requiredIndices <= rawData.length) return;

		var previous = rawData;
		var expandedLength = expandCapacity(previous.length, requiredIndices);
		rawData = new UInt16Array(expandedLength);

		for (index in 0...previous.length)
		{
			rawData[index] = previous[index];
		}
	}

	/**
	 * Writes an index value.
	 *
	 * @param indexID Index position to update.
	 * @param value Vertex index value.
	 */
	public inline function setIndex(indexID:Int, value:Int):Void
	{
		rawData[indexID] = value;
	}

	private function expandCapacity(current:Int, required:Int):Int
	{
		var capacity = current > 0 ? current : 1;
		while (capacity < required)
		{
			capacity <<= 1;
		}

		return capacity;
	}
}
