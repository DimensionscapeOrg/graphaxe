package cases.geom;

import gx.geom.Polygon;
import gx.math.Point;
import gx.rendering.IndexData;
import utest.Assert;
import utest.Test;

/** What the shapes a polygon is made as look like, and what it tells about any outline. */
class PolygonShapeTest extends Test
{
	private static inline var EPSILON:Float = 1e-9;

	public function testAnEllipseHasItsPointsAroundItsCentre():Void
	{
		var ellipse = Polygon.createEllipse(10, 20, 4, 2, 8);
		Assert.equals(8, ellipse.numVertices);
		for (index in 0...8)
		{
			var angle = index * Math.PI / 4;
			assertPoint(10 + 4 * Math.cos(angle), 20 + 2 * Math.sin(angle), ellipse.getVertex(index));
		}
		assertPoint(14, 20, ellipse.getVertex(0));
		assertPoint(10, 22, ellipse.getVertex(2));
	}

	public function testARounderEllipseHasMorePointsAndNeverFewerThanSix():Void
	{
		Assert.equals(6, Polygon.createCircle(0, 0, 1).numVertices);
		Assert.equals(6, Polygon.createCircle(0, 0, 100, 3).numVertices);
		Assert.equals(7, Polygon.createCircle(0, 0, 100, 7).numVertices);
		Assert.equals(158, Polygon.createCircle(0, 0, 100).numVertices);
		Assert.equals(48, Polygon.createEllipse(0, 0, 40, 20).numVertices);
	}

	public function testAnEllipseContainsWhatIsInItsCurveNotOnlyInItsPoints():Void
	{
		var ellipse = Polygon.createEllipse(10, 20, 4, 2, 6);
		Assert.isTrue(ellipse.contains(14, 20));
		Assert.isTrue(ellipse.contains(6, 20));
		Assert.isTrue(ellipse.contains(10, 22));
		Assert.isTrue(ellipse.contains(10, 18));
		Assert.isFalse(ellipse.contains(14.01, 20));
		Assert.isFalse(ellipse.contains(10, 22.01));
		// Its box has it, and it doesn't
		Assert.isFalse(ellipse.contains(13, 21.5));
		Assert.isTrue(ellipse.contains(12, 21.5));
	}

	public function testARectangleContainsItsEdges():Void
	{
		var rectangle = Polygon.createRectangle(10, 20, 30, 40);
		for (point in [[10.0, 20], [40.0, 20], [40.0, 60], [10.0, 60], [25.0, 40]]) Assert.isTrue(rectangle.contains(point[0], point[1]));
		for (point in [[9.9, 40], [40.1, 40], [25.0, 19.9], [25.0, 60.1]]) Assert.isFalse(rectangle.contains(point[0], point[1]));
	}

	public function testARoundRectangleGoesAroundItsCorners():Void
	{
		var shape = Polygon.createRoundRectangle(10, 20, 100, 60, 20, 10);
		Assert.equals(24, shape.numVertices);
		// From the right end of the lower right corner on, a quarter turn a corner
		assertPoint(110, 70, shape.getVertex(0));
		assertPoint(90, 80, shape.getVertex(5));
		assertPoint(30, 80, shape.getVertex(6));
		assertPoint(10, 70, shape.getVertex(11));
		assertPoint(10, 30, shape.getVertex(12));
		assertPoint(30, 20, shape.getVertex(17));
		assertPoint(90, 20, shape.getVertex(18));
		assertPoint(110, 30, shape.getVertex(23));
		assertPoint(90 + 20 * Math.cos(Math.PI / 10), 70 + 10 * Math.sin(Math.PI / 10), shape.getVertex(1));
		Assert.isTrue(shape.isConvex);
	}

	public function testARoundRectangleWithOneRadiusIsAsRoundBothWays():Void
	{
		var shape = Polygon.createRoundRectangle(0, 0, 40, 40, 8);
		Assert.equals(16, shape.numVertices);
		assertPoint(40, 32, shape.getVertex(0));
		assertPoint(32, 40, shape.getVertex(3));
		Assert.equals(12, Polygon.createRoundRectangle(0, 0, 40, 40, 1).numVertices);
	}

	public function testARoundRectangleContainsAllButWhatIsRoundedOff():Void
	{
		var shape = Polygon.createRoundRectangle(10, 20, 100, 60, 20, 10);
		for (point in [[30.0, 20], [90.0, 20], [10.0, 30], [110.0, 70], [60.0, 80], [60.0, 50], [16.0, 23.1], [104.0, 23.1], [104.0, 76.9], [16.0, 76.9]])
		{
			Assert.isTrue(shape.contains(point[0], point[1]), "in: " + point);
		}
		for (point in [[10.0, 20], [110.0, 20], [110.0, 80], [10.0, 80], [15.0, 22], [105.0, 22], [105.0, 78], [15.0, 78], [9.9, 50], [110.1, 50], [60.0, 19.9], [60.0, 80.1]])
		{
			Assert.isFalse(shape.contains(point[0], point[1]), "out: " + point);
		}
	}

	public function testAnyOutlineContainsWhatIsBetweenItsSides():Void
	{
		// A U, open at the top, given both ways around
		var points:Array<Float> = [0, 0, 10, 0, 10, 20, 20, 20, 20, 0, 30, 0, 30, 30, 0, 30];
		var u = new Polygon(points), turned = new Polygon(points);
		turned.reverse();
		for (shape in [u, turned])
		{
			for (point in [[5.0, 5], [25.0, 5], [15.0, 25], [5.0, 25], [29.0, 29]]) Assert.isTrue(shape.contains(point[0], point[1]), "in: " + point);
			for (point in [[15.0, 5], [15.0, 19], [-1.0, 5], [31.0, 5], [15.0, -1], [15.0, 31], [-5.0, 25], [35.0, 25]])
			{
				Assert.isFalse(shape.contains(point[0], point[1]), "out: " + point);
			}
		}

		var slanted = new Polygon([0, 0, 20, 10, 0, 20]);
		Assert.isTrue(slanted.contains(9, 5.5));
		Assert.isFalse(slanted.contains(11, 5));
		Assert.isTrue(slanted.contains(9, 14.5));
		Assert.isFalse(slanted.contains(11, 15));
	}

	public function testAShapeThatIsChangedIsNoLongerWhatItWasMadeAs():Void
	{
		var moved = Polygon.createRectangle(0, 0, 10, 10);
		moved.setVertex(2, 1, 1);
		Assert.isFalse(moved.contains(8, 8));

		var longer = Polygon.createRectangle(0, 0, 10, 10);
		longer.addVertices(-10, 5);
		Assert.isTrue(longer.contains(-5, 5));

		var shorter = Polygon.createRectangle(0, 0, 10, 10);
		shorter.numVertices = 3;
		Assert.isFalse(shorter.contains(2, 8));
		Assert.isTrue(shorter.contains(8, 2));

		// A copy is, and goes its own way
		var copy = Polygon.createCircle(0, 0, 10, 6).clone();
		Assert.isTrue(copy.contains(0, 9.9));
	}

	public function testAreaIsHalfOfWhatItsSidesSpan():Void
	{
		Assert.floatEquals(0, new Polygon().area);
		Assert.floatEquals(0, new Polygon([1, 2, 3, 4]).area);
		Assert.floatEquals(6, new Polygon([1, 1, 5, 1, 1, 4]).area);
		Assert.floatEquals(-6, new Polygon([1, 1, 1, 4, 5, 1]).area);
		Assert.floatEquals(700, new Polygon([0, 0, 10, 0, 10, 20, 20, 20, 20, 0, 30, 0, 30, 30, 0, 30]).area);
	}

	public function testConvexIsEveryCornerTurningTheSameWay():Void
	{
		Assert.isTrue(new Polygon().isConvex);
		Assert.isTrue(new Polygon([0, 0, 1, 1]).isConvex);
		Assert.isTrue(new Polygon([0, 0, 4, 0, 0, 3]).isConvex);
		Assert.isTrue(new Polygon([0, 0, 2, 0, 4, 0, 4, 3, 0, 3]).isConvex);
		Assert.isTrue(Polygon.createCircle(5, 5, 20).isConvex);
		// The corner that turns the other way may be any of them
		var dented:Array<Float> = [0, 0, 10, 0, 10, 10, 5, 2, 0, 10];
		for (start in 0...5)
		{
			Assert.isFalse(new Polygon(dented.slice(start * 2).concat(dented.slice(0, start * 2))).isConvex);
		}
	}

	public function testSimpleIsNoTwoSidesCrossing():Void
	{
		Assert.isTrue(new Polygon().isSimple);
		Assert.isTrue(new Polygon([0, 0, 4, 0, 0, 3]).isSimple);
		Assert.isTrue(new Polygon([0, 0, 4, 0, 4, 3, 0, 3]).isSimple);
		Assert.isTrue(new Polygon([0, 0, 10, 0, 10, 20, 20, 20, 20, 0, 30, 0, 30, 30, 0, 30]).isSimple);
		// Which two cross, and from where the outline begins, is all the same
		var crossed:Array<Float> = [0, 0, 10, 0, 10, 10, 4, -5, 0, 10];
		for (start in 0...5)
		{
			Assert.isFalse(new Polygon(crossed.slice(start * 2).concat(crossed.slice(0, start * 2))).isSimple);
		}
		Assert.isFalse(new Polygon([0, 0, 10, 10, 10, 0, 0, 10]).isSimple);
		// Upright and level sides, which have no slope one way
		Assert.isFalse(new Polygon([0, 5, 10, 5, 10, 0, 5, 0, 5, 10, 0, 10]).isSimple);
		// They would only meet if they went on
		Assert.isTrue(new Polygon([0, 0, 10, 0, 10, 10, 6, 1, 4, 1, 0, 10]).isSimple);
	}

	public function testTrianglesAreCountedFromTheOffset():Void
	{
		Assert.equals(0, new Polygon().numTriangles);
		Assert.equals(0, new Polygon([0, 0, 1, 1]).numTriangles);
		Assert.equals(0, new Polygon([0, 0, 1, 1]).triangulate().numIndices);
		Assert.equals(1, new Polygon([0, 0, 1, 0, 0, 1]).numTriangles);
		Assert.same([7, 8, 9, 7, 9, 10, 7, 10, 11, 7, 11, 12], indices(Polygon.createCircle(0, 0, 5, 6).triangulate(null, 7)));
		Assert.same([0, 1, 3, 1, 2, 3], indices(Polygon.createRectangle(0, 0, 5, 5).triangulate()));

		var generic = new Polygon([0, 0, 4, 0, 4, 1, 2, 1, 2, 3, 0, 3]);
		Assert.same([for (index in indices(generic.triangulate())) index + 100], indices(generic.triangulate(null, 100)));
	}

	public function testVerticesAreAddedAsPointsNumbersAndListsOfThem():Void
	{
		var polygon = new Polygon();
		polygon.addVertices();
		Assert.equals(0, polygon.numVertices);
		polygon.addVertices(1, 2, new Point(3, 4));
		polygon.addVertices([5, 6, new Point(7, 8)]);
		polygon.addVertices(new Point(9, 10));
		Assert.equals(5, polygon.numVertices);
		for (index in 0...5) assertPoint(index * 2 + 1, index * 2 + 2, polygon.getVertex(index));

		polygon.numVertices = -3;
		Assert.equals(0, polygon.numVertices);
	}

	public function testCopyingToVertexDataKeepsWhatIsThere():Void
	{
		var data = Polygon.createRectangle(1, 2, 3, 4).copyToVertexData();
		Assert.equals(4, data.numVertices);
		new Polygon([9, 9, 8, 8]).copyToVertexData(data, 1);
		Assert.equals(4, data.numVertices);
		var at = [for (id in 0...4) data.rawData[data.getVertexOffset(id)]];
		Assert.same([1.0, 9.0, 8.0, 1.0], at);
	}

	private static function indices(data:IndexData):Array<Int>
	{
		return [for (index in 0...data.numIndices) data.getIndex(index)];
	}

	private static function assertPoint(x:Float, y:Float, point:Point, ?pos:haxe.PosInfos):Void
	{
		Assert.floatEquals(x, point.x, EPSILON, pos);
		Assert.floatEquals(y, point.y, EPSILON, pos);
	}
}
