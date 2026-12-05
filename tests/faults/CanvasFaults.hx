package faults;

import gx.display.Canvas;
import gx.display.Sprite;
import gx.events.Event;
import support.GlRig;
import utest.Assert;
import utest.Test;

/**
 * What is changed as a frame is about to be drawn is in that frame, and so should a canvas be. It paints itself when it hears
 * of `Event.RENDER`, but who hears of that is settled before the first of them is told.
 * With `skipUnchangedFrames` no other frame is asked for either, so it stays as it was until something else changes.
 */
class CanvasFaults extends Test {
	public function testAddedAsAFrameIsDrawn():Void check(_ -> null);

	public function testDrawnOnAsAFrameIsDrawn():Void check(stage -> {
		var canvas = new Canvas();
		canvas.graphics.beginFill(0xFF0000).drawRect(0, 0, 10, 10).endFill();
		stage.addChild(canvas);
		canvas;
	});

	function check(before:Sprite->Null<Canvas>):Void {
		var rig = GlRig.open(0, "webgl2", 32);
		if (rig == null) {
			Assert.pass();
			return;
		}
		var stage = new Sprite(), canvas = before(stage);
		rig.runtime.stage.addChild(stage);
		rig.drawScreen();
		stage.addEventListener(Event.RENDER, function listen(_:Event) {
			stage.removeEventListener(Event.RENDER, listen);
			var one = canvas != null ? canvas : new Canvas();
			one.graphics.clear();
			one.graphics.beginFill(0x00FF00).drawRect(0, 0, 10, 10).endFill();
			if (canvas == null) stage.addChild(one);
		});
		Assert.equals("00FF00", StringTools.hex(rig.drawScreen().get(5, 5) & 0xFFFFFF, 6), "in the frame that it was changed for");
		stage.dispose();
		rig.dispose();
	}
}
