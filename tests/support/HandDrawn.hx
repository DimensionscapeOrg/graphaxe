package support;

import gx.display.BlendMode;

/**
 * What a picture should be, worked out here and not by the library: rectangles on whole pixels over an opaque background,
 * one after another. Each step is rounded to a byte as a graphics card does, so compare with a little slack.
 */
class HandDrawn {
	public final picture:PictureFixture;
	/** Whether a pixel may be drawn on: what masks and clips leave. Null is everywhere. **/
	public var inside:Null<(Int, Int) -> Bool> = null;

	/** Without a background it is clear, to be drawn on with what is opaque and put on another with `stamp`. **/
	public function new(width:Int, height:Int, ?background:Int) {
		picture = new PictureFixture(width, height);
		if (background != null) for (y in 0...height) for (x in 0...width) picture.set(x, y, 0xFF000000 | background);
	}

	/** What `draw` draws is only where `also` says as well. **/
	public function within(also:(Int, Int) -> Bool, draw:Void->Void):Void {
		var before = inside;
		inside = before == null ? also : (x, y) -> before(x, y) && also(x, y);
		draw();
		inside = before;
	}

	/** All of `layer`, moved by whole pixels and with every color passed through `change`. **/
	public function stamp(layer:HandDrawn, x:Int, y:Int, alpha:Float, blend:BlendMode, ?change:Int->Int):Void
		rect(x, y, layer.picture.width, layer.picture.height, (px, py) -> {
			var color = layer.picture.get(px, py);
			return change == null || color == 0 ? color : change(color);
		}, 0xFFFFFF, alpha, blend);

	/** `color` tells the ARGB of each pixel of the rectangle, counted from its corner; `clip` is x, y, width and height. **/
	public function rect(x:Int, y:Int, width:Int, height:Int, color:(Int, Int) -> Int, tint:Int, alpha:Float, blend:BlendMode, ?clip:Array<Int>):Void {
		for (row in 0...height) for (column in 0...width) {
			var px = x + column, py = y + row;
			if (px < 0 || py < 0 || px >= picture.width || py >= picture.height || (inside != null && !inside(px, py))) continue;
			if (clip != null && (px < clip[0] || py < clip[1] || px >= clip[0] + clip[2] || py >= clip[1] + clip[3])) continue;
			var from = color(column, row);
			if (from >>> 24 == 0) continue;
			var a = (from >>> 24) / 255 * alpha, under = picture.get(px, py), result = 0xFF000000;
			for (shift in [0, 8, 16]) {
				var plain = ((from >> shift) & 255) / 255 * (((tint >> shift) & 255) / 255), s = plain * a, d = ((under >> shift) & 255) / 255;
				var mixed = switch (blend) {
					case BlendMode.ADD: s + d;
					case BlendMode.MULTIPLY: s * d + d * (1 - a);
					case BlendMode.SCREEN: s + d * (1 - s);
					case BlendMode.SUBTRACT: d - s;
					case BlendMode.LIGHTEN: s > d ? s : d;
					case BlendMode.DARKEN: s < d ? s : d;
					case BlendMode.ERASE: d * (1 - a);
					// These read what is under them, and mix the result in by alpha
					case BlendMode.OVERLAY: mix(d, d < 0.5 ? 2 * plain * d : 1 - 2 * (1 - plain) * (1 - d), a);
					case BlendMode.HARDLIGHT: mix(d, plain < 0.5 ? 2 * plain * d : 1 - 2 * (1 - plain) * (1 - d), a);
					case BlendMode.DIFFERENCE: mix(d, Math.abs(d - plain), a);
					case BlendMode.EXCLUSION: mix(d, d + plain - 2 * d * plain, a);
					case BlendMode.INVERT: mix(d, 1 - d, a);
					case BlendMode.COLOR_DODGE: mix(d, plain >= 1 ? (d > 0 ? 1 : 0) : Math.min(1, d / (1 - plain)), a);
					case BlendMode.COLOR_BURN: mix(d, plain <= 0 ? (d < 1 ? 0 : 1) : 1 - Math.min(1, (1 - d) / plain), a);
					default: s + d * (1 - a);
				}
				result |= Math.round((mixed < 0 ? 0 : mixed > 1 ? 1 : mixed) * 255) << shift;
			}
			picture.set(px, py, result);
		}
	}

	static inline function mix(from:Float, to:Float, part:Float):Float return from + (to - from) * part;
}
