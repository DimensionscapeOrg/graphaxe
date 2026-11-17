package gx.display._internal;

import gx._internal.nanovg.NanoVGDrawContext;
import gx.display.CanvasGradient;
import gx.display.CanvasGradientStop;
import gx.math.Matrix;
import haxe.io.Bytes;

/** Uses a clamped texture as the paint for gradients with interior stops. */
@:dox(hide)
class NanoVGGradientRamps
{
	private static inline var RAMP_STEPS = 1024;
	private static inline var RADIAL_RADIUS = 256;
	private static inline var RADIAL_SIZE = RADIAL_RADIUS * 2 + 1;

	private final pixels:Map<String, Bytes> = [];
	private final images:Map<String, Int> = [];

	public function new() {}

	public function apply(context:NanoVGDrawContext, gradient:CanvasGradient):Bool
	{
		var radial = gradient.isRadial;
		var dx = gradient.toX - gradient.fromX, dy = gradient.toY - gradient.fromY;
		if (radial ? gradient.innerRadius < 0 || gradient.outerRadius <= gradient.innerRadius : dx * dx + dy * dy < 1e-12) return false;
		var width = radial ? RADIAL_SIZE : RAMP_STEPS + 1;
		var height = radial ? RADIAL_SIZE : 1;
		var inner = radial ? gradient.innerRadius / gradient.outerRadius : 0.0;
		var stops = gradient.stops();
		var key = (radial ? 'radial/$inner/' : "linear/") + [for (stop in stops) '${stop.offset}/${(stop.color : Int)}/${stop.alpha}'].join("|");
		var image = images.get(key);
		if (image == null)
		{
			var data = pixels.get(key);
			if (data == null)
			{
				var strip = makeStrip(stops);
				data = radial ? makeDisk(strip, inner) : strip;
				pixels.set(key, data);
			}
			image = context.createImageRGBA(width, height, data, false);
			if (image <= 0) return false;
			images.set(key, image);
		}
		var matrix:Matrix;
		if (radial)
		{
			var unit = gradient.outerRadius / RADIAL_RADIUS;
			var half = width * unit * 0.5;
			matrix = new Matrix(unit, 0, 0, unit, gradient.fromX - half, gradient.fromY - half);
		}
		else
		{
			var x = dx / RAMP_STEPS, y = dy / RAMP_STEPS;
			var length = Math.sqrt(dx * dx + dy * dy);
			// Align the endpoint coordinates with texel centers.
			matrix = new Matrix(x, y, -dy / length, dx / length, gradient.fromX - x * 0.5, gradient.fromY - y * 0.5);
		}
		context.fillImagePaint(image, width, height, matrix, 1.0);
		return true;
	}

	public function finishFrame(context:NanoVGDrawContext):Void
	{
		for (image in images) context.deleteImage(image);
		for (key in pixels.keys()) if (!images.exists(key)) pixels.remove(key);
		images.clear();
	}

	public function clear():Void
	{
		pixels.clear();
	}

	private static function makeStrip(stops:Array<CanvasGradientStop>):Bytes
	{
		var strip = Bytes.alloc((RAMP_STEPS + 1) * 4);
		var next = 1;
		for (index in 0...(RAMP_STEPS + 1))
		{
			var offset = index / RAMP_STEPS;
			while (offset > stops[next].offset) next++;
			var left = stops[next - 1], right = stops[next];
			var mix = (offset - left.offset) / (right.offset - left.offset);
			// Interpolate color and opacity independently, then premultiply for upload.
			var alpha = left.alpha + (right.alpha - left.alpha) * mix;
			var leftWeight = (1 - mix) * alpha, rightWeight = mix * alpha;
			var start = index * 4;
			strip.set(start, Math.round(left.color.red * leftWeight + right.color.red * rightWeight));
			strip.set(start + 1, Math.round(left.color.green * leftWeight + right.color.green * rightWeight));
			strip.set(start + 2, Math.round(left.color.blue * leftWeight + right.color.blue * rightWeight));
			strip.set(start + 3, Math.round(alpha * 255));
		}
		return strip;
	}

	private static function makeDisk(strip:Bytes, inner:Float):Bytes
	{
		var pixels = Bytes.alloc(RADIAL_SIZE * RADIAL_SIZE * 4);
		var scale = RAMP_STEPS / (1 - inner);
		for (row in 0...RADIAL_SIZE)
		{
			var y = row - RADIAL_RADIUS;
			for (column in 0...RADIAL_SIZE)
			{
				var x = column - RADIAL_RADIUS;
				var offset = (Math.sqrt(x * x + y * y) / RADIAL_RADIUS - inner) * scale;
				var sample = Math.round(Math.max(0, Math.min(RAMP_STEPS, offset)));
				pixels.setInt32((row * RADIAL_SIZE + column) * 4, strip.getInt32(sample * 4));
			}
		}
		return pixels;
	}
}
