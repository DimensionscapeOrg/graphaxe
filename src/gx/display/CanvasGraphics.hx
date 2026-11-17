package gx.display;

import gx.display.CanvasGradient;
import gx.display._internal.CanvasCommand;
import gx.math.Matrix;
import gx.math.Rectangle;
import gx.utils.Color;

/**
 * Immediate-mode drawing command builder used by {@link Canvas}.
 */
class CanvasGraphics
{
	private var batchDepth:Int = 0;
	private var bounds:Rectangle = new Rectangle();
	private var changePending:Bool = false;
	private var commands:Array<CanvasCommand> = [];
	private var hasBounds:Bool = false;
	private var hasCurrentPoint:Bool = false;
	private var currentStrokeThickness:Float = 0.0;
	private var currentX:Float = 0.0;
	private var currentY:Float = 0.0;
	private var onChange:Void->Void;

	/**
	 * Creates a command buffer.
	 *
	 * @param onChange Callback invoked whenever drawing commands change.
	 */
	public function new(onChange:Void->Void)
	{
		this.onChange = onChange;
	}

	/**
	 * Starts a batched update block that coalesces change notifications.
	 *
	 * @return This graphics object for chaining.
	 */
	public function beginUpdate():CanvasGraphics
	{
		batchDepth++;
		return this;
	}

	/**
	 * Ends a batched update block and flushes any pending change notification.
	 *
	 * @return This graphics object for chaining.
	 */
	public function endUpdate():CanvasGraphics
	{
		if (batchDepth > 0)
		{
			batchDepth--;
		}
		if (batchDepth == 0 && changePending)
		{
			changePending = false;
			if (onChange != null) onChange();
		}
		return this;
	}

	/**
	 * Clears all drawing commands and bounds.
	 *
	 * @return This graphics object for chaining.
	 */
	public function clear():CanvasGraphics
	{
		commands.resize(0);
		commands.push(CanvasCommand.Clear);
		hasBounds = false;
		hasCurrentPoint = false;
		currentStrokeThickness = 0.0;
		currentX = 0.0;
		currentY = 0.0;
		bounds.setTo(0.0, 0.0, 0.0, 0.0);
		invalidate();
		return this;
	}

	/**
	 * Begins a solid fill.
	 *
	 * @param color Fill color.
	 * @param alpha Fill alpha in the range `0..1`.
	 * @return This graphics object for chaining.
	 */
	public function beginFill(color:Color = Color.WHITE, alpha:Float = 1.0):CanvasGraphics
	{
		commands.push(CanvasCommand.BeginFill(color, alpha));
		invalidate();
		return this;
	}

	/**
	 * Ends the current fill.
	 *
	 * @return This graphics object for chaining.
	 */
	/**
		Begins a fill that ramps along a line.

		Coordinates are in canvas space, so the ramp is positioned
		against the shapes it fills rather than against their bounds:

		```haxe
		graphics.beginLinearGradientFill(0, 0, 96, 96, 0xC98A4E, 0x7A4A1E)
			.drawCircle(48, 48, 48)
			.endFill();
		```

		@param fromX Ramp start, x.
		@param fromY Ramp start, y.
		@param toX Ramp end, x.
		@param toY Ramp end, y.
		@param fromColor Colour at the start.
		@param toColor Colour at the end.
		@param fromAlpha Alpha at the start.
		@param toAlpha Alpha at the end.
		@param interior Optional stops between the two endpoints, sorted by offset.
		@return This instance, for chaining.
	**/
	public function beginLinearGradientFill(fromX:Float, fromY:Float, toX:Float, toY:Float, fromColor:Color, toColor:Color, fromAlpha:Float = 1.0,
			toAlpha:Float = 1.0, ?interior:Array<CanvasGradientStop>):CanvasGraphics
	{
		commands.push(CanvasCommand.BeginGradientFill(CanvasGradient.linear(fromX, fromY, toX, toY, fromColor, toColor, fromAlpha, toAlpha, interior)));
		invalidate();
		return this;
	}

	/**
		Begins a fill that ramps outward from a centre.

		@param centerX Centre, x.
		@param centerY Centre, y.
		@param innerRadius Where the ramp begins; zero starts at the centre.
		@param outerRadius Where the ramp ends.
		@param innerColor Colour at the centre.
		@param outerColor Colour at the rim.
		@param innerAlpha Alpha at the centre.
		@param outerAlpha Alpha at the rim.
		@param paintTransform Optional matrix from gradient coordinates to canvas coordinates.
		@param interior Optional stops between the two endpoints, sorted by offset.
		@return This instance, for chaining.
	**/
	public function beginRadialGradientFill(centerX:Float, centerY:Float, innerRadius:Float, outerRadius:Float, innerColor:Color, outerColor:Color,
			innerAlpha:Float = 1.0, outerAlpha:Float = 1.0, ?paintTransform:Matrix, ?interior:Array<CanvasGradientStop>):CanvasGraphics
	{
		commands.push(CanvasCommand.BeginGradientFill(CanvasGradient.radial(centerX, centerY, innerRadius, outerRadius, innerColor, outerColor, innerAlpha,
			outerAlpha, paintTransform, interior)));
		invalidate();
		return this;
	}

	/** Fills the next paths with one image or a repeating tile. */
	public function beginBitmapFill(bitmap:BitmapData, ?transform:Matrix, alpha:Float = 1.0, repeat:Bool = false):CanvasGraphics
	{
		commands.push(CanvasCommand.BeginBitmapFill(new CanvasBitmapPaint(bitmap, transform, alpha, repeat)));
		invalidate();
		return this;
	}

	public function endFill():CanvasGraphics
	{
		commands.push(CanvasCommand.EndFill);
		invalidate();
		return this;
	}

	/**
	 * Sets the active stroke style.
	 *
	 * @param thickness Stroke thickness. Non-positive values clear the stroke.
	 * @param color Stroke color.
	 * @param alpha Stroke alpha in the range `0..1`.
	 * @return This graphics object for chaining.
	 */
	public function lineStyle(thickness:Float = 1.0, color:Color = Color.BLACK, alpha:Float = 1.0):CanvasGraphics
	{
		if (thickness <= 0.0 || alpha <= 0.0)
		{
			currentStrokeThickness = 0.0;
			commands.push(CanvasCommand.ClearStroke);
		}
		else
		{
			currentStrokeThickness = thickness;
			commands.push(CanvasCommand.SetStroke(thickness, color, alpha));
		}

		invalidate();
		return this;
	}

	/**
	 * Clears the active stroke style.
	 *
	 * @return This graphics object for chaining.
	 */
	public inline function clearStroke():CanvasGraphics
	{
		return lineStyle(0.0, Color.BLACK, 0.0);
	}

	/**
	 * Moves the current drawing cursor.
	 *
	 * @param x Target x-coordinate.
	 * @param y Target y-coordinate.
	 * @return This graphics object for chaining.
	 */
	public function moveTo(x:Float, y:Float):CanvasGraphics
	{
		hasCurrentPoint = true;
		currentX = x;
		currentY = y;
		commands.push(CanvasCommand.MoveTo(x, y));
		invalidate();
		return this;
	}

	/**
	 * Adds a straight line segment.
	 *
	 * @param x Target x-coordinate.
	 * @param y Target y-coordinate.
	 * @return This graphics object for chaining.
	 */
	public function lineTo(x:Float, y:Float):CanvasGraphics
	{
		ensureCurrentPoint();
		commands.push(CanvasCommand.LineTo(x, y));
		includeSegment(currentX, currentY, x, y, currentStrokeThickness);
		currentX = x;
		currentY = y;
		invalidate();
		return this;
	}

	/**
	 * Adds a quadratic curve segment.
	 *
	 * @param controlX Control-point x-coordinate.
	 * @param controlY Control-point y-coordinate.
	 * @param anchorX End-point x-coordinate.
	 * @param anchorY End-point y-coordinate.
	 * @return This graphics object for chaining.
	 */
	public function curveTo(controlX:Float, controlY:Float, anchorX:Float, anchorY:Float):CanvasGraphics
	{
		ensureCurrentPoint();
		commands.push(CanvasCommand.CurveTo(controlX, controlY, anchorX, anchorY));
		includePoint(currentX, currentY, currentStrokeThickness * 0.5);
		includePoint(controlX, controlY, currentStrokeThickness * 0.5);
		includePoint(anchorX, anchorY, currentStrokeThickness * 0.5);
		currentX = anchorX;
		currentY = anchorY;
		invalidate();
		return this;
	}

	/**
	 * Adds a cubic curve segment.
	 *
	 * @param controlX1 First control-point x-coordinate.
	 * @param controlY1 First control-point y-coordinate.
	 * @param controlX2 Second control-point x-coordinate.
	 * @param controlY2 Second control-point y-coordinate.
	 * @param anchorX End-point x-coordinate.
	 * @param anchorY End-point y-coordinate.
	 * @return This graphics object for chaining.
	 */
	public function cubicCurveTo(controlX1:Float, controlY1:Float, controlX2:Float, controlY2:Float, anchorX:Float, anchorY:Float):CanvasGraphics
	{
		ensureCurrentPoint();
		commands.push(CanvasCommand.CubicCurveTo(controlX1, controlY1, controlX2, controlY2, anchorX, anchorY));
		includePoint(currentX, currentY, currentStrokeThickness * 0.5);
		includePoint(controlX1, controlY1, currentStrokeThickness * 0.5);
		includePoint(controlX2, controlY2, currentStrokeThickness * 0.5);
		includePoint(anchorX, anchorY, currentStrokeThickness * 0.5);
		currentX = anchorX;
		currentY = anchorY;
		invalidate();
		return this;
	}

	/**
	 * Closes the current path.
	 *
	 * @return This graphics object for chaining.
	 */
	public function closePath():CanvasGraphics
	{
		if (!hasCurrentPoint) return this;
		commands.push(CanvasCommand.ClosePath);
		invalidate();
		return this;
	}

	/**
	 * Adds a closed polygon to the current fill. A hole cuts out an area of a
	 * surrounding contour in the same fill. Input winding may be either direction.
	 *
	 * @param coordinates Interleaved x, y coordinates, with at least three vertices.
	 * @param hole Whether this contour subtracts from the fill.
	 * @return This graphics object for chaining.
	 */
	public function drawContour(coordinates:Array<Float>, hole:Bool = false):CanvasGraphics
	{
		if (coordinates.length < 6 || coordinates.length % 2 != 0) return this;
		var last = coordinates.length - 2;
		var area = 0.0;
		var previous = last;
		var index = 0;
		while (index <= last)
		{
			area += coordinates[previous] * coordinates[index + 1] - coordinates[index] * coordinates[previous + 1];
			previous = index;
			index += 2;
		}

		var reverse = (area < 0.0) != hole;
		var step = reverse ? -2 : 2;
		index = reverse ? last : 0;
		beginUpdate();
		moveTo(coordinates[index], coordinates[index + 1]);
		index += step;
		while (index >= 0 && index <= last)
		{
			lineTo(coordinates[index], coordinates[index + 1]);
			index += step;
		}
		closePath();
		if (hole) commands.push(CanvasCommand.MarkPathHole);
		endUpdate();
		return this;
	}

	/**
	 * Adds a rectangle primitive.
	 *
	 * @param x Rectangle x-coordinate.
	 * @param y Rectangle y-coordinate.
	 * @param width Rectangle width.
	 * @param height Rectangle height.
	 * @return This graphics object for chaining.
	 */
	public function drawRect(x:Float, y:Float, width:Float, height:Float):CanvasGraphics
	{
		if (width <= 0.0 || height <= 0.0) return this;
		commands.push(CanvasCommand.DrawRect(x, y, width, height));
		includeRect(x, y, width, height, currentStrokeThickness * 0.5);
		invalidate();
		return this;
	}

	/**
	 * Adds a rounded rectangle primitive.
	 *
	 * @param x Rectangle x-coordinate.
	 * @param y Rectangle y-coordinate.
	 * @param width Rectangle width.
	 * @param height Rectangle height.
	 * @param ellipseWidth Corner ellipse width; 0 draws a plain rectangle.
	 * @param ellipseHeight Optional corner ellipse height. `null` reuses `ellipseWidth`; 0 draws a plain rectangle.
	 * @return This graphics object for chaining.
	 */
	public function drawRoundRect(x:Float, y:Float, width:Float, height:Float, ellipseWidth:Float, ?ellipseHeight:Float):CanvasGraphics
	{
		// `ellipseWidth` is a diameter, not a radius -- the Flash signature,
		// kept because that is what the name has meant for twenty years.
		// If you are working from a design measured in `border-radius`,
		// reach for `drawRoundRectComplex` instead: it takes radii, and
		// takes one per corner.
		if (width <= 0.0 || height <= 0.0) return this;
		var resolvedEllipseHeight = ellipseHeight != null ? ellipseHeight : ellipseWidth;
		// No rounding is a plain rectangle, as in Flash and OpenFL
		if (ellipseWidth <= 0.0 || resolvedEllipseHeight <= 0.0) return drawRect(x, y, width, height);
		commands.push(CanvasCommand.DrawRoundRect(x, y, width, height, ellipseWidth, resolvedEllipseHeight));
		includeRect(x, y, width, height, currentStrokeThickness * 0.5);
		invalidate();
		return this;
	}

	/**
		A rounded rectangle whose corners each carry their own radius.

		Radii, and in CSS order -- top-left, top-right, bottom-right,
		bottom-left -- because that is the order a design is written in,
		and because two of the three backends take it that way natively
		(NanoVG's `nvgRoundedRectVarying`, the browser's `roundRect`).
		Note this differs from OpenFL's `drawRoundRectComplex`, which
		reads top-left, top-right, bottom-*left*, bottom-right.

		Radii too large for their edge are scaled down together, the way
		CSS resolves the same overlap, so an over-rounded corner shrinks
		the whole shape's rounding evenly instead of folding into itself.

		```haxe
		// a chat bubble: square where it meets its own tail
		graphics.beginFill(0x3E301E)
			.drawRoundRectComplex(0, 0, 240, 44, 4, 14, 14, 14)
			.endFill();
		```

		@param topLeft Corner radius, top-left.
		@param topRight Corner radius, top-right.
		@param bottomRight Corner radius, bottom-right.
		@param bottomLeft Corner radius, bottom-left.
		@return This instance, for chaining.
	**/
	public function drawRoundRectComplex(x:Float, y:Float, width:Float, height:Float, topLeft:Float, topRight:Float, bottomRight:Float,
			bottomLeft:Float):CanvasGraphics
	{
		if (width <= 0.0 || height <= 0.0) return this;

		var tl = topLeft > 0.0 ? topLeft : 0.0;
		var tr = topRight > 0.0 ? topRight : 0.0;
		var br = bottomRight > 0.0 ? bottomRight : 0.0;
		var bl = bottomLeft > 0.0 ? bottomLeft : 0.0;

		// CSS 9.1: find the tightest edge, and if any edge is oversubscribed
		// scale every radius by that one factor. Clamping each corner on its
		// own would leave the shape lopsided.
		var scale = 1.0;
		if (tl + tr > 0.0) scale = Math.min(scale, width / (tl + tr));
		if (bl + br > 0.0) scale = Math.min(scale, width / (bl + br));
		if (tl + bl > 0.0) scale = Math.min(scale, height / (tl + bl));
		if (tr + br > 0.0) scale = Math.min(scale, height / (tr + br));

		if (scale < 1.0)
		{
			tl *= scale;
			tr *= scale;
			br *= scale;
			bl *= scale;
		}

		commands.push(CanvasCommand.DrawRoundRectComplex(x, y, width, height, tl, tr, br, bl));
		includeRect(x, y, width, height, currentStrokeThickness * 0.5);
		invalidate();
		return this;
	}

	/**
	 * Adds a circle primitive.
	 *
	 * @param x Circle center x-coordinate.
	 * @param y Circle center y-coordinate.
	 * @param radius Circle radius.
	 * @return This graphics object for chaining.
	 */
	public function drawCircle(x:Float, y:Float, radius:Float):CanvasGraphics
	{
		if (radius <= 0.0) return this;
		commands.push(CanvasCommand.DrawCircle(x, y, radius));
		includeRect(x - radius, y - radius, radius * 2.0, radius * 2.0, currentStrokeThickness * 0.5);
		invalidate();
		return this;
	}

	/**
	 * Adds an ellipse primitive.
	 *
	 * @param x Ellipse x-coordinate.
	 * @param y Ellipse y-coordinate.
	 * @param width Ellipse width.
	 * @param height Ellipse height.
	 * @return This graphics object for chaining.
	 */
	public function drawEllipse(x:Float, y:Float, width:Float, height:Float):CanvasGraphics
	{
		if (width <= 0.0 || height <= 0.0) return this;
		commands.push(CanvasCommand.DrawEllipse(x, y, width, height));
		includeRect(x, y, width, height, currentStrokeThickness * 0.5);
		invalidate();
		return this;
	}

	/** @return `true` when no drawable bounds have been produced yet. */
	public function isEmpty():Bool
	{
		return !hasBounds;
	}

	/**
	 * Returns the measured local bounds of the current command list.
	 *
	 * @param out Optional rectangle to reuse.
	 * @return Current measured bounds.
	 */
	public function copyBounds(?out:Rectangle):Rectangle
	{
		if (out == null) out = new Rectangle();
		return hasBounds ? out.copyFrom(bounds) : out.setTo(0.0, 0.0, 0.0, 0.0);
	}

	@:dox(hide)
	@:allow(gx.display.Canvas)
	@:allow(gx.display._internal)
	private inline function __getCommandsUnsafe():Array<CanvasCommand>
	{
		return commands;
	}

	private inline function invalidate():Void
	{
		if (batchDepth > 0)
		{
			changePending = true;
			return;
		}
		if (onChange != null) onChange();
	}

	private inline function ensureCurrentPoint():Void
	{
		if (hasCurrentPoint) return;
		hasCurrentPoint = true;
		currentX = 0.0;
		currentY = 0.0;
		commands.push(CanvasCommand.MoveTo(0.0, 0.0));
	}

	private function includeSegment(x1:Float, y1:Float, x2:Float, y2:Float, thickness:Float):Void
	{
		includePoint(x1, y1, thickness * 0.5);
		includePoint(x2, y2, thickness * 0.5);
	}

	private function includeRect(x:Float, y:Float, width:Float, height:Float, padding:Float):Void
	{
		includeBounds(x - padding, y - padding, width + padding * 2.0, height + padding * 2.0);
	}

	private function includePoint(x:Float, y:Float, padding:Float = 0.0):Void
	{
		includeBounds(x - padding, y - padding, padding * 2.0, padding * 2.0);
	}

	private function includeBounds(x:Float, y:Float, width:Float, height:Float):Void
	{
		if (!hasBounds)
		{
			hasBounds = true;
			bounds.setTo(x, y, width, height);
			return;
		}

		var left = Math.min(bounds.x, x);
		var top = Math.min(bounds.y, y);
		var right = Math.max(bounds.right, x + width);
		var bottom = Math.max(bounds.bottom, y + height);
		bounds.setTo(left, top, right - left, bottom - top);
	}
}
