package;

import gx.display.Canvas;
import gx.display.Sprite;
import gx.events.Event;
import gx.text.TextField;
import gx.text.TextFormat;

/**
	A proof that the new canvas fills draw the same on every backend.

	Three rows: the linear ramp, the radial one, and the per-corner round
	rectangle including a deliberately over-radiused case that has to be
	clamped rather than folded inside out. Run it once per backend and the
	pictures should be indistinguishable.
**/
class Main extends Sprite
{
	public function new()
	{
		super();
		addEventListener(Event.ADDED_TO_STAGE, onAddedToStage);
	}

	private function onAddedToStage(_):Void
	{
		removeEventListener(Event.ADDED_TO_STAGE, onAddedToStage);

		label("linear: 135 degrees, a face ramp", 40, 24);
		var row = canvasAt(40, 52);
		var pen = row.graphics;
		pen.beginUpdate();
		// six pairs, drawn as faces at their real sizes
		var pairs = [
			[0xC98A4E, 0x7A4A1E], [0x8FAF77, 0x4E6A3A], [0xA98FD1, 0x5E4A8A],
			[0xD17F8F, 0x8A3E50], [0x7FB0A9, 0x3E6A63], [0xB8A15C, 0x6E5A1E]
		];
		for (index in 0...pairs.length)
		{
			var x = index * 88.0;
			pen.beginLinearGradientFill(x, 0, x + 72, 72, pairs[index][0], pairs[index][1])
				.drawCircle(x + 36, 36, 36)
				.endFill();
		}
		// alpha has to ramp too, not just colour
		pen.beginLinearGradientFill(544, 0, 616, 0, 0xE9A13B, 0xE9A13B, 1.0, 0.0)
			.drawRect(544, 0, 72, 72)
			.endFill();
		// the control: flat alpha through the ordinary solid fill, which
		// predates gradients entirely. If this is wrong too, the fault is
		// in how the surface reaches the texture, not in the ramp.
		pen.beginFill(0xE9A13B, 1.0).drawRect(632, 0, 18, 72).endFill();
		pen.beginFill(0xE9A13B, 0.75).drawRect(650, 0, 18, 72).endFill();
		pen.beginFill(0xE9A13B, 0.50).drawRect(668, 0, 18, 72).endFill();
		pen.beginFill(0xE9A13B, 0.25).drawRect(686, 0, 18, 72).endFill();
		pen.endUpdate();
		row.sync();

		label("radial: inner radius, outer radius", 40, 148);
		var ring = canvasAt(40, 176);
		var inkR = ring.graphics;
		inkR.beginUpdate();
		inkR.beginRadialGradientFill(36, 36, 0, 36, 0xF5C77E, 0x3E301E)
			.drawCircle(36, 36, 36)
			.endFill();
		// a non-zero inner radius: flat core, then the ramp
		inkR.beginRadialGradientFill(124, 36, 18, 36, 0x8FAF77, 0x191510)
			.drawCircle(124, 36, 36)
			.endFill();
		// a gradient under a non-circular path, to prove it is a fill not a shape
		inkR.beginRadialGradientFill(248, 36, 0, 60, 0xA98FD1, 0x231C14)
			.drawRect(212, 0, 120, 72)
			.endFill();
		inkR.endUpdate();
		ring.sync();

		label("per-corner radii, CSS order, over-radius clamped", 40, 272);
		var bubbles = canvasAt(40, 300);
		var inkB = bubbles.graphics;
		inkB.beginUpdate();
		// a chat bubble: square where the tail meets it
		inkB.beginFill(0x251E16).drawRoundRectComplex(0, 0, 150, 64, 4, 14, 14, 14).endFill();
		inkB.beginFill(0x3E301E).drawRoundRectComplex(170, 0, 150, 64, 14, 4, 14, 14).endFill();
		// radii far larger than the box: must scale down together, not overlap
		inkB.beginFill(0xE9A13B).drawRoundRectComplex(340, 0, 150, 64, 200, 200, 200, 200).endFill();
		// one rounded corner only
		inkB.beginFill(0x8FAF77).drawRoundRectComplex(510, 0, 150, 64, 0, 0, 32, 0).endFill();
		// a gradient inside a per-corner rect: the two features composed
		inkB.beginLinearGradientFill(680, 0, 830, 64, 0xC98A4E, 0x7A4A1E)
			.drawRoundRectComplex(680, 0, 150, 64, 4, 14, 14, 14)
			.endFill();
		inkB.endUpdate();
		bubbles.sync();

		label("stroked, to prove the path closes cleanly", 40, 396);
		var outline = canvasAt(40, 424);
		var inkO = outline.graphics;
		inkO.beginUpdate();
		inkO.lineStyle(2, 0xF2E9DC, 1.0);
		inkO.beginLinearGradientFill(0, 0, 150, 64, 0x3E6A63, 0x191510)
			.drawRoundRectComplex(1, 1, 148, 62, 4, 14, 14, 14)
			.endFill();
		inkO.endUpdate();
		outline.sync();
	}

	private function canvasAt(x:Float, y:Float):Canvas
	{
		var canvas = new Canvas();
		canvas.resolution = 2;
		canvas.x = x;
		canvas.y = y;
		addChild(canvas);
		return canvas;
	}

	private function label(words:String, x:Float, y:Float):Void
	{
		var field = new TextField(760, 20, words, new TextFormat(null, 14, 0xBFAF98));
		field.selectable = false;
		field.x = x;
		field.y = y;
		addChild(field);
	}
}
