package faults;

import gx.display.Quad;
import gx.display.Sprite;
import support.GlRig;
import support.PageAudit;
import utest.Assert;
import utest.Test;

/**
 * What is drawn as finely as the screen (`DisplayObject.nativeResolution`) over a stage drawn smaller is in the wrong place
 * when what holds it has been moved: `Painter.drawDeferredNative` puts the matrices together in the wrong order, as
 * `Matrix.concat` applies the one it is given first. Drawn at half the size, it is off by half of what its holder is moved by.
 */
class NativeResolutionFaults extends Test {
	public function testInSomethingMoved():Void {
		var rig = GlRig.open(0, "webgl2", 64);
		if (rig == null) {
			Assert.pass();
			return;
		}
		var holder = new Sprite(), one = new Quad(16, 8, 0xFFFFFF);
		holder.x = 20;
		holder.y = 12;
		one.nativeResolution = true;
		holder.addChild(one);
		rig.runtime.stage.addChild(holder);
		var should = rig.drawScreen();
		rig.runtime.renderScale = 0.5;
		Assert.isNull(PageAudit.unlike(rig.drawScreen(), should, 2));
		holder.dispose();
		rig.dispose();
	}
}
