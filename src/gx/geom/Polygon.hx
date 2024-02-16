package gx.geom;

import haxe.Rest;
import gx.errors.ArgumentError;
import gx.math.Point;
import gx.rendering.IndexData;
import gx.rendering.VertexData;
import gx.utils.Earcut;

/**
 * Mutable polygon helper with containment and triangulation utilities.
 */
class Polygon
{
	/** When `true`, generic polygon triangulation uses the Earcut algorithm. */
	public static var useEarcut:Bool = true;

	/** Signed polygon area. */
	public var area(get, never):Float;
	/** Returns `true` when all polygon corners are convex. */
	public var isConvex(get, never):Bool;
	/** Returns `true` when the polygon does not self-intersect. */
	public var isSimple(get, never):Bool;
	/** Number of triangles produced by a simple fan triangulation. */
	public var numTriangles(get, never):Int;
	/** Number of stored vertices. */
	public var numVertices(get, set):Int;

	private var coords:Array<Float>;
	private var shapeKind:PolygonShapeKind = Generic;

	/**
	 * Creates a polygon from a flattened coordinate array.
	 *
	 * @param vertices Optional flattened `x, y` coordinate array.
	 */
	public function new(?vertices:Array<Float>)
	{
		coords = vertices != null ? vertices.copy() : [];
	}

	/** Returns a copy of the polygon. */
	public function clone():Polygon
	{
		var clone = new Polygon(coords);
		clone.shapeKind = shapeKind;
		return clone;
	}

	/** Reverses the vertex winding order in place. */
	public function reverse():Void
	{
		var reversed:Array<Float> = [];
		var index = coords.length - 2;
		while (index >= 0)
		{
			reversed.push(coords[index]);
			reversed.push(coords[index + 1]);
			index -= 2;
		}

		coords = reversed;
	}

	/**
	 * Appends vertices to the polygon.
	 *
	 * Values may be supplied as `Point` instances, raw numbers, or arrays of those values.
	 *
	 * @param values Vertex values to append.
	 * @throws ArgumentError When a value cannot be interpreted as a vertex component.
	 */
	public function addVertices(values:Rest<Dynamic>):Void
	{
		if (values == null || values.length == 0) return;
		shapeKind = Generic;

		if (values.length == 1)
		{
			var single = values[0];
			if (Std.isOfType(single, Array))
			{
				var array:Array<Dynamic> = cast single;
				for (value in array) addSingleVertexValue(value);
				return;
			}
		}

		for (value in values)
		{
			addSingleVertexValue(value);
		}
	}

	/**
	 * Sets a vertex by index.
	 *
	 * @param index Vertex index to update.
	 * @param x New x coordinate.
	 * @param y New y coordinate.
	 * @throws ArgumentError When the index is invalid.
	 */
	public function setVertex(index:Int, x:Float, y:Float):Void
	{
		if (index < 0 || index >= numVertices)
		{
			throw new ArgumentError("Invalid index: " + index);
		}

		shapeKind = Generic;
		var offset = index * 2;

		coords[offset] = x;
		coords[offset + 1] = y;
	}

	/**
	 * Returns a vertex by index.
	 *
	 * @param index Vertex index to read.
	 * @param out Optional output point.
	 * @return The vertex in `out` or a new point.
	 * @throws ArgumentError When the index is invalid.
	 */
	public function getVertex(index:Int, ?out:Point):Point
	{
		if (index < 0 || index >= numVertices)
		{
			throw new ArgumentError("Invalid index: " + index);
		}

		if (out == null) out = new Point();
		var offset = index * 2;
		return out.setTo(coords[offset], coords[offset + 1]);
	}

	/**
	 * Returns `true` when the supplied point lies inside the polygon.
	 *
	 * @param x Point x coordinate.
	 * @param y Point y coordinate.
	 * @return Whether the point is contained.
	 */
	public function contains(x:Float, y:Float):Bool
	{
		return switch (shapeKind)
		{
			case Ellipse(centerX, centerY, radiusX, radiusY):
				var vx = x - centerX;
				var vy = y - centerY;
				var a = vx / radiusX;
				var b = vy / radiusY;
				a * a + b * b <= 1.0;

			case Rectangle(rectX, rectY, rectWidth, rectHeight):
				x >= rectX && x <= rectX + rectWidth && y >= rectY && y <= rectY + rectHeight;

			case RoundRectangle(rectX, rectY, rectWidth, rectHeight, radiusX, radiusY):
				containsRoundRectangle(rectX, rectY, rectWidth, rectHeight, radiusX, radiusY, x, y);

			case Generic:
				containsGeneric(x, y);
		}
	}

	/**
	 * Returns `true` when the supplied point lies inside the polygon.
	 *
	 * @param point The point to test.
	 * @return Whether the point is contained.
	 */
	public inline function containsPoint(point:Point):Bool
	{
		return point != null && contains(point.x, point.y);
	}

	/**
	 * Triangulates the polygon into index data.
	 *
	 * @param indexData Optional destination index data.
	 * @param offset Vertex id offset applied to generated indices.
	 * @return The populated index data object.
	 */
	public function triangulate(?indexData:IndexData, offset:Int = 0):IndexData
	{
		if (indexData == null) indexData = new IndexData();
		if (numTriangles == 0) return indexData;

		switch (shapeKind)
		{
			case Rectangle(_, _, _, _):
				indexData.addTriangle(offset, offset + 1, offset + 3);
				indexData.addTriangle(offset + 1, offset + 2, offset + 3);

			case Ellipse(_, _, _, _), RoundRectangle(_, _, _, _, _, _):
				triangulateConvex(indexData, offset);

			case Generic:
				if (useEarcut)
				{
					var indices = Earcut.earcut(coords);
					var index = 0;
					while (index < indices.length)
					{
						indexData.addTriangle(indices[index] + offset, indices[index + 1] + offset, indices[index + 2] + offset);
						index += 3;
					}
				}
				else
				{
					triangulateConvex(indexData, offset);
				}
		}

		return indexData;
	}

	/**
	 * Copies polygon vertices into vertex data positions.
	 *
	 * @param target Optional destination vertex data.
	 * @param targetVertexID First vertex id to write.
	 * @return The populated vertex data object.
	 */
	public function copyToVertexData(?target:VertexData, targetVertexID:Int = 0):VertexData
	{
		if (target == null) target = new VertexData();

		var requiredVertices = targetVertexID + numVertices;
		if (target.numVertices < requiredVertices)
		{
			target.setNumVertices(requiredVertices);
		}

		var sourceIndex = 0;
		var vertexID = targetVertexID;
		while (sourceIndex < coords.length)
		{
			target.setPosition(vertexID, coords[sourceIndex], coords[sourceIndex + 1]);
			sourceIndex += 2;
			vertexID++;
		}

		return target;
	}

	/**
	 * Creates a polygon from a flattened coordinate array.
	 *
	 * @param vector Flattened `x, y` coordinate array.
	 * @return A new polygon instance.
	 */
	public static function fromVector(vector:Array<Float>):Polygon
	{
		return new Polygon(vector);
	}

	/**
	 * Creates a circular polygon approximation.
	 *
	 * @param x Circle center x.
	 * @param y Circle center y.
	 * @param radius Circle radius.
	 * @param numSides Optional segment count. A default is chosen when negative.
	 * @return A new polygon instance.
	 */
	public static function createCircle(x:Float, y:Float, radius:Float, numSides:Int = -1):Polygon
	{
		return createEllipse(x, y, radius, radius, numSides);
	}

	/**
	 * Creates an elliptical polygon approximation.
	 *
	 * @param x Ellipse center x.
	 * @param y Ellipse center y.
	 * @param radiusX Horizontal radius.
	 * @param radiusY Vertical radius.
	 * @param numSides Optional segment count. A default is chosen when negative.
	 * @return A new polygon instance.
	 */
	public static function createEllipse(x:Float, y:Float, radiusX:Float, radiusY:Float, numSides:Int = -1):Polygon
	{
		if (numSides < 0) numSides = Math.ceil(Math.PI * (radiusX + radiusY) / 4.0);
		if (numSides < 6) numSides = 6;

		var vertices:Array<Float> = [];
		var angleDelta = 2.0 * Math.PI / numSides;
		var angle = 0.0;

		for (_ in 0...numSides)
		{
			vertices.push(Math.cos(angle) * radiusX + x);
			vertices.push(Math.sin(angle) * radiusY + y);
			angle += angleDelta;
		}

		var polygon = new Polygon(vertices);
		polygon.shapeKind = Ellipse(x, y, radiusX, radiusY);
		return polygon;
	}

	/**
	 * Creates an axis-aligned rectangle polygon.
	 *
	 * @param x Left edge.
	 * @param y Top edge.
	 * @param width Rectangle width.
	 * @param height Rectangle height.
	 * @return A new polygon instance.
	 */
	public static function createRectangle(x:Float, y:Float, width:Float, height:Float):Polygon
	{
		var polygon = new Polygon([x, y, x + width, y, x + width, y + height, x, y + height]);
		polygon.shapeKind = Rectangle(x, y, width, height);
		return polygon;
	}

	/**
	 * Creates a rounded rectangle polygon approximation.
	 *
	 * @param x Left edge.
	 * @param y Top edge.
	 * @param width Rectangle width.
	 * @param height Rectangle height.
	 * @param ellipseWidth Corner ellipse width.
	 * @param ellipseHeight Optional corner ellipse height. Uses `ellipseWidth` when omitted.
	 * @return A new polygon instance.
	 */
	public static function createRoundRectangle(x:Float, y:Float, width:Float, height:Float, ellipseWidth:Float, ?ellipseHeight:Float):Polygon
	{
		var radiusX = ellipseWidth;
		var radiusY = ellipseHeight == null || Math.isNaN(ellipseHeight) ? ellipseWidth : ellipseHeight;
		var verticesPerCorner = Math.ceil(Math.PI * (radiusX + radiusY) / 16.0);
		if (verticesPerCorner < 3) verticesPerCorner = 3;

		var angleDelta = (Math.PI * 0.5) / (verticesPerCorner - 1);
		var angle = 0.0;
		var offsetX = width - radiusX - radiusX;
		var offsetY = height - radiusY - radiusY;
		var horizontal = true;
		var vertices:Array<Float> = [];

		for (_ in 0...4)
		{
			for (_ in 0...verticesPerCorner)
			{
				vertices.push(offsetX + Math.cos(angle) * radiusX + x + radiusX);
				vertices.push(offsetY + Math.sin(angle) * radiusY + y + radiusY);
				angle += angleDelta;
			}

			angle -= angleDelta;
			if (horizontal)
			{
				offsetX = offsetX == 0.0 ? width - radiusX - radiusX : 0.0;
			}
			else
			{
				offsetY = offsetY == 0.0 ? height - radiusY - radiusY : 0.0;
			}

			horizontal = !horizontal;
		}

		var polygon = new Polygon(vertices);
		polygon.shapeKind = RoundRectangle(x, y, width, height, radiusX, radiusY);
		return polygon;
	}

	private function triangulateConvex(indexData:IndexData, offset:Int):Void
	{
		var lastVertex = numVertices - 1;
		var vertex = 1;
		while (vertex < lastVertex)
		{
			indexData.addTriangle(offset, offset + vertex, offset + vertex + 1);
			vertex++;
		}
	}

	private function containsGeneric(x:Float, y:Float):Bool
	{
		var oddNodes = false;
		var current = 0;
		var previous = numVertices - 1;

		while (current < numVertices)
		{
			var ix = coords[current * 2];
			var iy = coords[current * 2 + 1];
			var jx = coords[previous * 2];
			var jy = coords[previous * 2 + 1];

			if (((iy < y && jy >= y) || (jy < y && iy >= y))
				&& (ix <= x || jx <= x)
				&& (ix + (y - iy) / (jy - iy) * (jx - ix) < x))
			{
				oddNodes = !oddNodes;
			}

			previous = current;
			current++;
		}

		return oddNodes;
	}

	private static function containsRoundRectangle(x:Float, y:Float, width:Float, height:Float, radiusX:Float, radiusY:Float, pointX:Float, pointY:Float):Bool
	{
		if (pointX < x || pointY < y || pointX > x + width || pointY > y + height) return false;
		if (pointX >= x + radiusX && pointX <= x + width - radiusX) return true;
		if (pointY >= y + radiusY && pointY <= y + height - radiusY) return true;

		var centerX = pointX < x + radiusX ? x + radiusX : x + width - radiusX;
		var centerY = pointY < y + radiusY ? y + radiusY : y + height - radiusY;
		var vx = pointX - centerX;
		var vy = pointY - centerY;
		var a = vx / radiusX;
		var b = vy / radiusY;
		return a * a + b * b <= 1.0;
	}

	private function addSingleVertexValue(value:Dynamic):Void
	{
		if (Std.isOfType(value, Point))
		{
			var point:Point = cast value;
			coords.push(point.x);
			coords.push(point.y);
		}
		else if (Std.isOfType(value, Float) || Std.isOfType(value, Int))
		{
			coords.push(value);
		}
		else
		{
			throw new ArgumentError("Invalid polygon vertex value.");
		}
	}

	private function get_area():Float
	{
		var sum = 0.0;
		var coordCount = coords.length;
		if (coordCount < 6) return 0.0;

		var index = 0;
		while (index < coordCount)
		{
			sum += coords[index] * coords[(index + 3) % coordCount];
			sum -= coords[index + 1] * coords[(index + 2) % coordCount];
			index += 2;
		}

		return sum * 0.5;
	}

	private function get_isConvex():Bool
	{
		var coordCount = coords.length;
		if (coordCount < 6) return true;

		var index = 0;
		while (index < coordCount)
		{
			if (!isConvexTriangle(
				coords[index],
				coords[index + 1],
				coords[(index + 2) % coordCount],
				coords[(index + 3) % coordCount],
				coords[(index + 4) % coordCount],
				coords[(index + 5) % coordCount]))
			{
				return false;
			}

			index += 2;
		}

		return true;
	}

	private function get_isSimple():Bool
	{
		var coordCount = coords.length;
		if (coordCount <= 6) return true;

		var i = 0;
		while (i < coordCount)
		{
			var ax = coords[i];
			var ay = coords[i + 1];
			var bx = coords[(i + 2) % coordCount];
			var by = coords[(i + 3) % coordCount];
			var j = i + 4;
			var endJ = i + coordCount - 2;

			while (j < endJ)
			{
				var cx = coords[j % coordCount];
				var cy = coords[(j + 1) % coordCount];
				var dx = coords[(j + 2) % coordCount];
				var dy = coords[(j + 3) % coordCount];

				if (areVectorsIntersecting(ax, ay, bx, by, cx, cy, dx, dy))
				{
					return false;
				}

				j += 2;
			}

			i += 2;
		}

		return true;
	}

	private function get_numTriangles():Int
	{
		return numVertices >= 3 ? numVertices - 2 : 0;
	}

	private function get_numVertices():Int
	{
		return Std.int(coords.length / 2);
	}

	private function set_numVertices(value:Int):Int
	{
		if (value < 0) value = 0;
		shapeKind = Generic;

		var previous = numVertices;
		coords.resize(value * 2);
		if (previous < value)
		{
			var index = previous * 2;
			while (index < coords.length)
			{
				coords[index] = 0.0;
				coords[index + 1] = 0.0;
				index += 2;
			}
		}

		return value;
	}

	private static function isConvexTriangle(ax:Float, ay:Float, bx:Float, by:Float, cx:Float, cy:Float):Bool
	{
		return (ay - by) * (cx - bx) + (bx - ax) * (cy - by) >= 0.0;
	}

	private static function areVectorsIntersecting(ax:Float, ay:Float, bx:Float, by:Float, cx:Float, cy:Float, dx:Float, dy:Float):Bool
	{
		if ((ax == bx && ay == by) || (cx == dx && cy == dy)) return false;

		var abx = bx - ax;
		var aby = by - ay;
		var cdx = dx - cx;
		var cdy = dy - cy;
		var tDen = cdy * abx - cdx * aby;
		if (tDen == 0.0) return false;

		var t = (aby * (cx - ax) - abx * (cy - ay)) / tDen;
		if (t < 0.0 || t > 1.0) return false;

		var s = aby != 0.0 ? (cy - ay + t * cdy) / aby : (cx - ax + t * cdx) / abx;
		return s >= 0.0 && s <= 1.0;
	}
}

@:dox(hide)
private enum PolygonShapeKind
{
	Generic;
	Ellipse(x:Float, y:Float, radiusX:Float, radiusY:Float);
	Rectangle(x:Float, y:Float, width:Float, height:Float);
	RoundRectangle(x:Float, y:Float, width:Float, height:Float, radiusX:Float, radiusY:Float);
}
