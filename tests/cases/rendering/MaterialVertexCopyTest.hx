package cases.rendering;

import gx.math.Matrix;
import gx.rendering.IndexData;
import gx.rendering.Material;
import gx.rendering.VertexData;
import gx.rendering.VertexDataAttribute;
import gx.rendering.VertexDataFormat;
import lime.utils.Float32Array;
import lime.utils.UInt16Array;
import utest.Assert;
import utest.Test;

/**
 * Coverage for the loops that copy a mesh's vertices into a batch, which read and write through pointers on native
 * targets: where each number lands, that nothing else is touched, and that an empty mesh, with no array to point at,
 * is left alone.
 */
class MaterialVertexCopyTest extends Test
{
	public function testVerticesAreMovedAndTinted():Void
	{
		var source = quads(2);
		var target = filled(8 * 10);
		new Material().copyVertexDataToRaw(source, target, 1, new Matrix(2, 0, 0, 3, 100, 200), 0.5);
		for (vertex in 0...8) checkVertex(target, (vertex + 1) * 8, vertex);
		checkUntouched(target, 0, 8);
		checkUntouched(target, 8 * 9, 8 * 10);
	}

	public function testAQuadsVerticesAreCopiedTheSame():Void
	{
		var source = quads(1);
		var target = filled(8 * 6);
		new Material().copyQuadVertexDataToRaw(source, target, 1, new Matrix(2, 0, 0, 3, 100, 200), 0.5);
		for (vertex in 0...4) checkVertex(target, (vertex + 1) * 8, vertex);
		checkUntouched(target, 0, 8);
		checkUntouched(target, 8 * 5, 8 * 6);
	}

	public function testTurnedVertices():Void
	{
		var source = quads(1);
		var target = filled(8 * 4);
		new Material().copyQuadVertexDataToRaw(source, target, 0, new Matrix(0, 1, -1, 0, 10, 20), 1.0);
		// (x, y) goes to (10 - y, 20 + x)
		Assert.floatEquals(10 - y(2), target[16], 1e-4);
		Assert.floatEquals(20 + x(2), target[17], 1e-4);
	}

	public function testOtherNumbersOfAVertexComeToo():Void
	{
		var format = VertexDataFormat.custom([
			new VertexDataAttribute(VertexDataFormat.ATTRIBUTE_POSITION, 0, 2),
			new VertexDataAttribute("glow", 2, 1),
			new VertexDataAttribute(VertexDataFormat.ATTRIBUTE_TEX_COORDS, 3, 2),
			new VertexDataAttribute(VertexDataFormat.ATTRIBUTE_COLOR, 5, 4)
		], 9);
		var source = new VertexData(3, format);
		for (index in 0...27) source.rawData[index] = index + 1;
		var material = new WideMaterial(format);
		var target = filled(9 * 4);
		material.copyVertexDataToRaw(source, target, 1, new Matrix(1, 0, 0, 1, 1000, 0), 1.0);
		for (vertex in 0...3)
		{
			var from = vertex * 9, to = from + 9;
			Assert.floatEquals(from + 1 + 1000, target[to]);
			Assert.floatEquals(from + 3, target[to + 2]);
			Assert.floatEquals(from + 4, target[to + 3]);
			Assert.floatEquals((from + 6) * (from + 9), target[to + 5], 1e-3);
			Assert.floatEquals(from + 9, target[to + 8]);
		}
		checkUntouched(target, 0, 9);
	}

	public function testVerticesGoIntoOtherVertexData():Void
	{
		var target = new VertexData(1);
		target.rawData[0] = 77;
		new Material().copyVertexDataToTarget(quads(1), target, 1, new Matrix(1, 0, 0, 1, 5, 6), 0.5);
		Assert.equals(5, target.numVertices);
		Assert.floatEquals(77, target.rawData[0]);
		Assert.floatEquals(x(3) + 5, target.rawData[32], 1e-4);
		Assert.floatEquals(y(3) + 6, target.rawData[33], 1e-4);
		// Straight colour, with the alpha beside it
		Assert.floatEquals(red(3), target.rawData[36]);
		Assert.floatEquals(0.8 * 0.5, target.rawData[39]);
	}

	public function testIndicesAreMovedAlong():Void
	{
		var source = new IndexData();
		source.addTriangle(0, 1, 2);
		source.addTriangle(0, 2, 3);
		var target = new UInt16Array(10);
		for (index in 0...10) target[index] = 999;
		// The largest an index can be
		new Material().copyIndexDataToRaw(source, target, 2, 65532);
		Assert.same([999, 999, 65532, 65533, 65534, 65532, 65534, 65535, 999, 999], [for (index in 0...10) target[index]]);
	}

	public function testAnEmptyMeshIsLeftAlone():Void
	{
		var material = new Material(), target = filled(8), indices = new UInt16Array(2);
		material.copyVertexDataToRaw(new VertexData(0), target, 0, new Matrix(), 1.0);
		material.copyVertexDataToTarget(new VertexData(0), new VertexData(0), 0, new Matrix(), 1.0);
		material.copyIndexDataToRaw(new IndexData(), indices, 0, 0);
		checkUntouched(target, 0, 8);
	}

	static inline function x(vertex:Int):Float
	{
		return vertex * 1.5;
	}

	static inline function y(vertex:Int):Float
	{
		return vertex * vertex * 0.5;
	}

	static inline function red(vertex:Int):Float
	{
		return vertex * 0.1;
	}

	/** Vertices, each unlike the rest, with an alpha of 0.8. **/
	static function quads(count:Int):VertexData
	{
		var data = new VertexData(count * 4);
		for (vertex in 0...count * 4)
		{
			var at = vertex * 8;
			data.rawData[at] = x(vertex);
			data.rawData[at + 1] = y(vertex);
			data.rawData[at + 2] = vertex * 0.01;
			data.rawData[at + 3] = vertex * 0.02;
			data.rawData[at + 4] = red(vertex);
			data.rawData[at + 5] = 0.25;
			data.rawData[at + 6] = 1.0;
			data.rawData[at + 7] = 0.8;
		}
		return data;
	}

	/** A vertex of `quads` twice as far across, three times as far down, along by (100, 200), at half alpha. **/
	static function checkVertex(target:Float32Array, at:Int, vertex:Int):Void
	{
		Assert.floatEquals(x(vertex) * 2 + 100, target[at], 1e-4);
		Assert.floatEquals(y(vertex) * 3 + 200, target[at + 1], 1e-4);
		Assert.floatEquals(vertex * 0.01, target[at + 2]);
		Assert.floatEquals(vertex * 0.02, target[at + 3]);
		// The colour is multiplied by the alpha as it goes
		Assert.floatEquals(red(vertex) * 0.4, target[at + 4]);
		Assert.floatEquals(0.25 * 0.4, target[at + 5]);
		Assert.floatEquals(0.4, target[at + 6]);
		Assert.floatEquals(0.4, target[at + 7]);
	}

	static function filled(length:Int):Float32Array
	{
		var array = new Float32Array(length);
		for (index in 0...length) array[index] = -5;
		return array;
	}

	static function checkUntouched(target:Float32Array, first:Int, end:Int):Void
	{
		for (index in first...end) Assert.floatEquals(-5, target[index]);
	}
}

/** A material whose vertices have more to them than usual. **/
private class WideMaterial extends Material
{
	final format:VertexDataFormat;

	public function new(format:VertexDataFormat)
	{
		this.format = format;
		super();
	}

	override public function getVertexFormat():VertexDataFormat
	{
		return format;
	}
}
