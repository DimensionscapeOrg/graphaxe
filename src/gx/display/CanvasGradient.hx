package gx.display;

import gx.utils.Color;

/**
	A two-stop gradient used as a canvas fill.

	Two stops rather than an arbitrary ramp, because that is what every
	backend Graphaxe draws through supports natively: NanoVG's
	`nvgLinearGradient` and `nvgRadialGradient` take an inner and an
	outer colour, Cairo takes stops, and the browser canvas takes stops.
	Keeping the shape to two means a gradient renders identically
	everywhere instead of being emulated on the one backend that cannot
	express it.

	Coordinates are in the canvas' own space, the same space the drawing
	commands use.
**/
class CanvasGradient
{
	/** A gradient along the line from one point to another. */
	public static function linear(fromX:Float, fromY:Float, toX:Float, toY:Float, fromColor:Color, toColor:Color, fromAlpha:Float = 1.0,
			toAlpha:Float = 1.0):CanvasGradient
	{
		var gradient = new CanvasGradient();
		gradient.isRadial = false;
		gradient.fromX = fromX;
		gradient.fromY = fromY;
		gradient.toX = toX;
		gradient.toY = toY;
		gradient.fromColor = fromColor;
		gradient.toColor = toColor;
		gradient.fromAlpha = fromAlpha;
		gradient.toAlpha = toAlpha;
		return gradient;
	}

	/**
		A gradient from an inner radius out to an outer one, centred on a
		point. An inner radius of zero starts the ramp at the centre.
	**/
	public static function radial(centerX:Float, centerY:Float, innerRadius:Float, outerRadius:Float, innerColor:Color, outerColor:Color,
			innerAlpha:Float = 1.0, outerAlpha:Float = 1.0):CanvasGradient
	{
		var gradient = new CanvasGradient();
		gradient.isRadial = true;
		gradient.fromX = centerX;
		gradient.fromY = centerY;
		gradient.toX = innerRadius;
		gradient.toY = outerRadius;
		gradient.fromColor = innerColor;
		gradient.toColor = outerColor;
		gradient.fromAlpha = innerAlpha;
		gradient.toAlpha = outerAlpha;
		return gradient;
	}

	/** Whether this ramps outward from a centre rather than along a line. */
	public var isRadial(default, null):Bool = false;

	/** Linear: the start point. Radial: the centre. */
	public var fromX(default, null):Float = 0.0;

	public var fromY(default, null):Float = 0.0;

	/** Linear: the end point. Radial: the inner and outer radii. */
	public var toX(default, null):Float = 0.0;

	public var toY(default, null):Float = 0.0;

	/** Linear: the colour at the start. Radial: the colour at the centre. */
	public var fromColor(default, null):Color = Color.WHITE;

	public var fromAlpha(default, null):Float = 1.0;

	/** Linear: the colour at the end. Radial: the colour at the rim. */
	public var toColor(default, null):Color = Color.WHITE;

	public var toAlpha(default, null):Float = 1.0;

	/** Radial only, and the same value as `toX`. */
	public var innerRadius(get, never):Float;

	/** Radial only, and the same value as `toY`. */
	public var outerRadius(get, never):Float;

	private function new() {}

	private inline function get_innerRadius():Float
	{
		return toX;
	}

	private inline function get_outerRadius():Float
	{
		return toY;
	}
}
