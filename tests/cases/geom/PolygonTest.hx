package cases.geom;

import gx.errors.ArgumentError;
import gx.geom.Polygon;
import gx.math.Point;
import gx.rendering.IndexData;
import gx.rendering.VertexData;
import utest.Assert;
import utest.Test;

class PolygonTest extends Test
{
	public function testPolygonCopiesVertexInputAndSupportsMixedMutation():Void
	{
		var source = [1.0, 2.0, 3.0, 4.0];
		var copied = Polygon.fromVector(source);
		source[0] = 99.0;

		var first = copied.getVertex(0);
		Assert.floatEquals(1.0, first.x);
		Assert.floatEquals(2.0, first.y);

		var polygon = new Polygon();
		polygon.addVertices([new Point(0.0, 0.0), 4.0, 0.0, new Point(4.0, 3.0), 0.0, 3.0]);

		Assert.equals(4, polygon.numVertices);
		Assert.floatEquals(12.0, polygon.area);

		var reused = new Point();
		Assert.isTrue(polygon.getVertex(2, reused) == reused);
		Assert.floatEquals(4.0, reused.x);
		Assert.floatEquals(3.0, reused.y);

		polygon.numVertices = 5;
		Assert.equals(5, polygon.numVertices);
		Assert.floatEquals(0.0, polygon.getVertex(4).x);
		Assert.floatEquals(0.0, polygon.getVertex(4).y);

		polygon.setVertex(4, 2.0, 1.5);
		Assert.floatEquals(2.0, polygon.getVertex(4).x);
		Assert.floatEquals(1.5, polygon.getVertex(4).y);

		polygon.numVertices = 4;
		var clone = polygon.clone();
		polygon.setVertex(0, -5.0, -5.0);

		Assert.floatEquals(0.0, clone.getVertex(0).x);
		Assert.floatEquals(0.0, clone.getVertex(0).y);
	}

	public function testPolygonReportsGeometryFlagsAndWinding():Void
	{
		var square = new Polygon([0.0, 0.0, 4.0, 0.0, 4.0, 3.0, 0.0, 3.0]);
		var concave = new Polygon([0.0, 0.0, 4.0, 0.0, 4.0, 1.0, 2.0, 1.0, 2.0, 3.0, 0.0, 3.0]);
		var bowtie = new Polygon([0.0, 0.0, 3.0, 3.0, 0.0, 3.0, 3.0, 0.0]);

		Assert.isTrue(square.isConvex);
		Assert.isTrue(square.isSimple);
		Assert.equals(2, square.numTriangles);
		Assert.floatEquals(12.0, square.area);

		square.reverse();
		Assert.floatEquals(-12.0, square.area);

		Assert.isFalse(concave.isConvex);
		Assert.isTrue(concave.isSimple);
		Assert.isFalse(bowtie.isSimple);
	}

	public function testPolygonBuiltInShapesContainPointsAndExportGeometry():Void
	{
		var rectangle = Polygon.createRectangle(10.0, 20.0, 30.0, 40.0);
		var ellipse = Polygon.createEllipse(5.0, 5.0, 4.0, 2.0, 4);
		var roundRectangle = Polygon.createRoundRectangle(0.0, 0.0, 10.0, 10.0, 4.0);
		var generic = new Polygon([0.0, 0.0, 2.0, 0.0, 3.0, 1.0, 1.0, 3.0]);

		Assert.isTrue(rectangle.contains(10.0, 20.0));
		Assert.isTrue(rectangle.containsPoint(new Point(25.0, 35.0)));
		Assert.isFalse(rectangle.contains(45.0, 35.0));
		Assert.isFalse(rectangle.containsPoint(null));

		Assert.equals(6, ellipse.numVertices);
		Assert.isTrue(ellipse.contains(5.0, 5.0));
		Assert.isFalse(ellipse.contains(10.0, 5.0));

		Assert.isTrue(roundRectangle.contains(5.0, 5.0));
		Assert.isFalse(roundRectangle.contains(0.5, 0.5));

		var seeded = new IndexData();
		seeded.addTriangle(9, 8, 7);
		var triangulated = rectangle.triangulate(seeded, 2);
		Assert.isTrue(triangulated == seeded);
		Assert.same([9, 8, 7, 2, 3, 5, 3, 4, 5], toIntArray(triangulated));

		var genericIndices = generic.triangulate();
		Assert.equals(generic.numTriangles * 3, genericIndices.numIndices);
		Assert.same([0, 1, 2, 3], uniqueSorted(toIntArray(genericIndices)));

		var vertexData = rectangle.copyToVertexData(new VertexData(1), 1);
		Assert.equals(5, vertexData.numVertices);
		assertPosition(vertexData, 0, 0.0, 0.0);
		assertPosition(vertexData, 1, 10.0, 20.0);
		assertPosition(vertexData, 2, 40.0, 20.0);
		assertPosition(vertexData, 3, 40.0, 60.0);
		assertPosition(vertexData, 4, 10.0, 60.0);
	}

	public function testPolygonRejectsInvalidIndicesAndVertexValues():Void
	{
		var polygon = Polygon.createRectangle(0.0, 0.0, 4.0, 3.0);

		assertArgumentError(function():Void
		{
			polygon.getVertex(-1);
		}, "Invalid index: -1");

		assertArgumentError(function():Void
		{
			polygon.getVertex(4);
		}, "Invalid index: 4");

		assertArgumentError(function():Void
		{
			polygon.setVertex(5, 0.0, 0.0);
		}, "Invalid index: 5");

		assertArgumentError(function():Void
		{
			polygon.addVertices(cast { x: 1.0, y: 2.0 });
		}, "Invalid polygon vertex value.");
	}

	private static function assertPosition(vertexData:VertexData, vertexID:Int, expectedX:Float, expectedY:Float):Void
	{
		var offset = vertexData.getVertexOffset(vertexID);
		Assert.floatEquals(expectedX, vertexData.rawData[offset]);
		Assert.floatEquals(expectedY, vertexData.rawData[offset + 1]);
	}

	private static function assertArgumentError(callback:Void->Void, expectedMessage:String):Void
	{
		var error:ArgumentError = null;

		try
		{
			callback();
		}
		catch (caught:ArgumentError)
		{
			error = caught;
		}

		Assert.notNull(error);
		Assert.equals(expectedMessage, error.message);
	}

	private static function toIntArray(indexData:IndexData):Array<Int>
	{
		var result:Array<Int> = [];

		for (index in 0...indexData.numIndices)
		{
			result.push(indexData.getIndex(index));
		}

		return result;
	}

	private static function uniqueSorted(values:Array<Int>):Array<Int>
	{
		var seen = new Map<Int, Bool>();
		var result:Array<Int> = [];

		for (value in values)
		{
			if (!seen.exists(value))
			{
				seen.set(value, true);
				result.push(value);
			}
		}

		result.sort(function(left:Int, right:Int):Int
		{
			return left - right;
		});
		return result;
	}
}
