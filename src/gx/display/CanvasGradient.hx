package gx.display;

import gx.math.Matrix;
import gx.utils.Color;
import haxe.ds.ReadOnlyArray;

/**
	A gradient used as a canvas fill. Coordinates are in the canvas' own
	space. Optional interior stops have increasing offsets between 0 and 1.
**/
class CanvasGradient
{
	/** A gradient along the line from one point to another. */
	public static function linear(fromX:Float, fromY:Float, toX:Float, toY:Float, fromColor:Color, toColor:Color, fromAlpha:Float = 1.0,
			toAlpha:Float = 1.0, ?interior:Array<CanvasGradientStop>):CanvasGradient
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
		gradient.interior = copyInterior(interior);
		return gradient;
	}

	/**
		A gradient from an inner radius out to an outer one, centred on a
		point. An inner radius of zero starts the ramp at the centre.
	**/
	public static function radial(centerX:Float, centerY:Float, innerRadius:Float, outerRadius:Float, innerColor:Color, outerColor:Color,
			innerAlpha:Float = 1.0, outerAlpha:Float = 1.0, ?paintTransform:Matrix, ?interior:Array<CanvasGradientStop>):CanvasGradient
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
		gradient.interior = copyInterior(interior);
		gradient.paintTransform = paintTransform == null ? null : paintTransform.clone();
		return gradient;
	}

	/** Whether this ramps outward from a centre rather than along a line. */
	public var isRadial(default, null):Bool = false;

	/** Maps a radial ramp from its own coordinates into canvas space. */
	public var paintTransform(default, null):Null<Matrix>;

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
	public var interior(default, null):ReadOnlyArray<CanvasGradientStop>;

	/** Radial only, and the same value as `toX`. */
	public var innerRadius(get, never):Float;

	/** Radial only, and the same value as `toY`. */
	public var outerRadius(get, never):Float;

	private function new() {}

	public function stops():Array<CanvasGradientStop>
	{
		var result:Array<CanvasGradientStop> = [{offset: 0.0, color: fromColor, alpha: fromAlpha}];
		for (stop in interior) result.push(stop);
		result.push({offset: 1.0, color: toColor, alpha: toAlpha});
		return result;
	}

	private static function copyInterior(interior:Array<CanvasGradientStop>):Array<CanvasGradientStop>
	{
		if (interior == null) return [];
		var previous = 0.0;
		var result = new Array<CanvasGradientStop>();
		for (stop in interior)
		{
			if (stop == null || !Math.isFinite(stop.offset) || stop.offset <= previous || stop.offset >= 1
				|| !Math.isFinite(stop.alpha) || stop.alpha < 0 || stop.alpha > 1) throw "Invalid interior canvas gradient stop.";
			result.push({offset: stop.offset, color: stop.color, alpha: stop.alpha});
			previous = stop.offset;
		}
		return result;
	}

	private inline function get_innerRadius():Float
	{
		return toX;
	}

	private inline function get_outerRadius():Float
	{
		return toY;
	}
}
