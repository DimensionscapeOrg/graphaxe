package gx.display;

import gx.geom.Polygon;
import gx.rendering.IndexData;
import gx.rendering.VertexData;

/**
 * Filled vector-shape container built from triangulated polygons.
 */
class Shape extends DisplayObjectContainer
{
	private var currentPath:Array<Float> = [];
	private var fillAlpha:Float = 1.0;
	private var fillColor:Int = 0xFFFFFF;
	private var polygons:Array<Polygon> = [];

	/** Creates an empty shape. */
	public function new()
	{
		super();
		interactiveChildren = false;
	}

	/** Disposes generated polygons and child meshes. */
	public override function dispose():Void
	{
		polygons.resize(0);
		currentPath.resize(0);
		super.dispose();
	}

	@:dox(hide)
	public override function __hitTestLocal(localX:Float, localY:Float):DisplayObject
	{
		if (!__passesHitTestMaskAndClip(localX, localY)) return null;

		for (polygon in polygons)
		{
			if (polygon.contains(localX, localY))
			{
				return this;
			}
		}

		return null;
	}

	@:dox(hide)
	@:noCompletion
	public override function __hitTestMaskLocal(localX:Float, localY:Float):DisplayObject
	{
		if (!visible) return null;
		if (clipRect != null && !clipRect.contains(localX, localY)) return null;

		for (polygon in polygons)
		{
			if (polygon.contains(localX, localY))
			{
				return this;
			}
		}

		return null;
	}

	/**
	 * Draws a circle as a filled polygon.
	 *
	 * @param x Circle center x-coordinate.
	 * @param y Circle center y-coordinate.
	 * @param radius Circle radius.
	 * @param numSides Optional tessellation count. Negative values let Graphaxe choose.
	 */
	public function drawCircle(x:Float, y:Float, radius:Float, numSides:Int = -1):Void
	{
		drawPolygon(Polygon.createCircle(x, y, radius, numSides));
	}

	/**
	 * Draws an ellipse as a filled polygon.
	 *
	 * @param x Ellipse x-coordinate.
	 * @param y Ellipse y-coordinate.
	 * @param width Ellipse width.
	 * @param height Ellipse height.
	 * @param numSides Optional tessellation count. Negative values let Graphaxe choose.
	 */
	public function drawEllipse(x:Float, y:Float, width:Float, height:Float, numSides:Int = -1):Void
	{
		if (width <= 0.0 || height <= 0.0) return;

		var radiusX = width * 0.5;
		var radiusY = height * 0.5;
		drawPolygon(Polygon.createEllipse(x + radiusX, y + radiusY, radiusX, radiusY, numSides));
	}

	/**
	 * Draws a filled rectangle.
	 *
	 * @param x Rectangle x-coordinate.
	 * @param y Rectangle y-coordinate.
	 * @param width Rectangle width.
	 * @param height Rectangle height.
	 */
	public function drawRectangle(x:Float, y:Float, width:Float, height:Float):Void
	{
		if (width <= 0.0 || height <= 0.0) return;
		drawPolygon(Polygon.createRectangle(x, y, width, height));
	}

	/**
	 * Draws a filled rounded rectangle.
	 *
	 * @param x Rectangle x-coordinate.
	 * @param y Rectangle y-coordinate.
	 * @param width Rectangle width.
	 * @param height Rectangle height.
	 * @param ellipseWidth Corner ellipse width.
	 * @param ellipseHeight Optional corner ellipse height.
	 */
	public function drawRoundRectangle(x:Float, y:Float, width:Float, height:Float, ellipseWidth:Float, ?ellipseHeight:Float):Void
	{
		if (width <= 0.0 || height <= 0.0 || ellipseWidth <= 0.0) return;
		drawPolygon(Polygon.createRoundRectangle(x, y, width, height, ellipseWidth, ellipseHeight));
	}

	/**
	 * Begins a fill used by subsequent path drawing calls.
	 *
	 * @param color Fill color in `0xRRGGBB` form.
	 * @param alpha Fill alpha in the range `0..1`.
	 * @return This shape for chaining.
	 */
	public function beginFill(color:Int = 0xFFFFFF, alpha:Float = 1.0):Shape
	{
		closeCurrentPathIfNeeded();
		fillColor = color;
		fillAlpha = alpha;
		return this;
	}

	/**
	 * Ends the current fill and closes any pending path.
	 *
	 * @return This shape for chaining.
	 */
	public function endFill():Shape
	{
		closeCurrentPathIfNeeded(true);
		fillColor = 0xFFFFFF;
		fillAlpha = 1.0;
		return this;
	}

	/**
	 * Moves the current path cursor.
	 *
	 * @param x Target x-coordinate.
	 * @param y Target y-coordinate.
	 */
	public function moveTo(x:Float, y:Float):Void
	{
		closeCurrentPathIfNeeded();
		currentPath.resize(0);
		currentPath.push(x);
		currentPath.push(y);
	}

	/**
	 * Adds a straight path segment.
	 *
	 * @param x Target x-coordinate.
	 * @param y Target y-coordinate.
	 */
	public function lineTo(x:Float, y:Float):Void
	{
		if (currentPath.length == 0)
		{
			currentPath.push(0.0);
			currentPath.push(0.0);
		}

		currentPath.push(x);
		currentPath.push(y);
		drawPathIfClosed();
	}

	/**
	 * Adds a quadratic path segment.
	 *
	 * @param controlX Control-point x-coordinate.
	 * @param controlY Control-point y-coordinate.
	 * @param anchorX End-point x-coordinate.
	 * @param anchorY End-point y-coordinate.
	 */
	public function curveTo(controlX:Float, controlY:Float, anchorX:Float, anchorY:Float):Void
	{
		if (currentPath.length == 0)
		{
			currentPath.push(0.0);
			currentPath.push(0.0);
		}

		var lastX = currentPath[currentPath.length - 2];
		var lastY = currentPath[currentPath.length - 1];
		tesselateQuadraticCurve(lastX, lastY, controlX, controlY, anchorX, anchorY, currentPath);
		drawPathIfClosed();
	}

	/**
	 * Replays declarative graphics data into the shape.
	 *
	 * @param graphicsData Fill and path commands to draw.
	 */
	public function drawGraphicsData(graphicsData:Array<ShapeGraphicsData>):Void
	{
		if (graphicsData == null) return;

		for (entry in graphicsData)
		{
			switch (entry)
			{
				case SolidFill(color, alpha):
					beginFill(color, alpha);

				case Path(commands):
					if (commands == null) continue;

					for (command in commands)
					{
						switch (command)
						{
							case MoveTo(x, y):
								moveTo(x, y);

							case LineTo(x, y):
								lineTo(x, y);

							case CurveTo(controlX, controlY, anchorX, anchorY):
								curveTo(controlX, controlY, anchorX, anchorY);
						}
					}

				case EndFill:
					endFill();
			}
		}
	}

	/** Removes all generated polygons and child meshes. */
	public function clear():Void
	{
		removeChildren(0, -1, true);
		polygons.resize(0);
		currentPath.resize(0);
	}

	/**
	 * Draws a polygon either from a {@link gx.geom.Polygon} or a flat point array.
	 *
	 * @param polygonOrPoints Polygon instance or flat `[x0, y0, x1, y1, ...]` point list.
	 */
	public function drawPolygon(polygonOrPoints:Dynamic):Void
	{
		var polygon:Polygon = null;

		if (Std.isOfType(polygonOrPoints, Polygon))
		{
			polygon = cast polygonOrPoints;
		}
		else if (Std.isOfType(polygonOrPoints, Array))
		{
			var points:Array<Float> = cast polygonOrPoints;
			if (points == null || points.length < 6 || (points.length & 1) != 0) return;
			polygon = Polygon.fromVector(points.copy());
		}

		if (polygon == null || polygon.numVertices < 3) return;
		appendPolygon(polygon);
	}

	private function appendPolygon(polygon:Polygon):Void
	{
		var vertexData = polygon.copyToVertexData(new VertexData());
		var indexData = polygon.triangulate(new IndexData());

		for (vertexID in 0...vertexData.numVertices)
		{
			vertexData.setTexCoords(vertexID, 0.0, 0.0);
			vertexData.setColor(vertexID, fillColor);
			vertexData.setAlpha(vertexID, fillAlpha);
		}

		addChild(new Mesh(vertexData, indexData));
		polygons.push(polygon);
	}

	private function closeCurrentPathIfNeeded(forceClose:Bool = false):Void
	{
		if (currentPath.length < 6) return;

		var firstX = currentPath[0];
		var firstY = currentPath[1];
		var lastX = currentPath[currentPath.length - 2];
		var lastY = currentPath[currentPath.length - 1];
		var isClosed = lastX == firstX && lastY == firstY;

		if (!isClosed && forceClose)
		{
			currentPath.push(firstX);
			currentPath.push(firstY);
		}

		drawPathIfClosed();
	}

	private function drawPathIfClosed():Void
	{
		if (currentPath.length < 6) return;

		var lastX = currentPath[currentPath.length - 2];
		var lastY = currentPath[currentPath.length - 1];
		if (lastX == currentPath[0] && lastY == currentPath[1])
		{
			var pathCopy = currentPath.copy();
			currentPath.resize(0);
			drawPolygon(Polygon.fromVector(pathCopy));
		}
	}

	private static function tesselateQuadraticCurve(startX:Float, startY:Float, controlX:Float, controlY:Float, endX:Float, endY:Float, output:Array<Float>, iterationCount:Int = 0):Void
	{
		var c1x = (startX + controlX) * 0.5;
		var c1y = (startY + controlY) * 0.5;
		var c2x = (controlX + endX) * 0.5;
		var c2y = (controlY + endY) * 0.5;
		var ax = (c1x + c2x) * 0.5;
		var ay = (c1y + c2y) * 0.5;

		if (iterationCount >= 6)
		{
			output.push(ax);
			output.push(ay);
			output.push(endX);
			output.push(endY);
			return;
		}

		var diffX = endX - startX;
		var diffY = endY - startY;
		var lengthSquared = diffX * diffX + diffY * diffY;
		if (lengthSquared < 1.0)
		{
			output.push(endX);
			output.push(endY);
			return;
		}

		var angle1 = Math.atan2(controlY - startY, controlX - startX) * 180.0 / Math.PI;
		var angle2 = Math.atan2(endY - controlY, endX - controlX) * 180.0 / Math.PI;
		var angleDelta = angle2 - angle1;

		while (angleDelta > 180.0) angleDelta -= 360.0;
		while (angleDelta < -180.0) angleDelta += 360.0;
		angleDelta = Math.abs(angleDelta);

		if (angleDelta <= 1.0)
		{
			output.push(endX);
			output.push(endY);
			return;
		}

		var nextIteration = iterationCount + 1;
		tesselateQuadraticCurve(startX, startY, c1x, c1y, ax, ay, output, nextIteration);
		tesselateQuadraticCurve(ax, ay, c2x, c2y, endX, endY, output, nextIteration);
	}
}
