package cases.rendering;

import gx.display.Quad;
import gx.display.Sprite;
import gx.filters.ColorMatrixFilter;
import gx.math.Matrix;
import gx.rendering.AntialiasMode;
import support.GlRig;
import support.PageAudit;
import utest.Assert;
import utest.Test;

/**
 * What is drawn as finely as the screen (`DisplayObject.nativeResolution`) over a stage that is drawn smaller, or smoothed, is
 * where it would be without that, whatever holds it. Drawn at half the size, it was off by half of what its holder is moved by.
 */
class NativeResolutionWebGlTest extends Test {
	static inline final SIZE = 64;

	/** Something filtered isn't cut to the size of the smaller stage. */
	public function testFiltered():Void {
		var rig = GlRig.READS_SCREEN ? GlRig.open(0, "webgl2", SIZE) : null;
		if (rig == null) {
			Assert.pass();
			return;
		}
		var one = new Quad(16, 8, 0xFFFFFF);
		one.x = 40;
		one.y = 48;
		one.nativeResolution = true;
		one.filter = new ColorMatrixFilter([1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]);
		rig.runtime.stage.addChild(one);
		var should = rig.drawScreen();
		Assert.equals(0xFFFFFFFF, should.get(50, 50));
		rig.runtime.renderScale = 0.5;
		var wrong = PageAudit.unlike(rig.drawScreen(), should, 2);
		Assert.isNull(wrong, wrong);
		one.dispose();
		rig.dispose();
	}

	public function testWhateverHoldsIt():Void {
		var rig = GlRig.READS_SCREEN ? GlRig.open(0, "webgl2", SIZE) : null;
		if (rig == null) {
			Assert.pass();
			return;
		}
		var holders = [
			"moved" => new Matrix(1, 0, 0, 1, 20, 12),
			"scaled" => new Matrix(2, 0, 0, 1.5, 4, 0),
			"turned" => new Matrix(0, 1, -1, 0, 40, 8),
			"turned and scaled" => new Matrix(0, 1.5, -2, 0, 48, 6)
		];
		for (named => at in holders) for (within in [new Matrix(), new Matrix(1, 0, 0, 1, 6, 4), new Matrix(0.5, 0, 0, 0.5, 8, 10)])
			for (host in [new Matrix(), new Matrix(0.75, 0, 0, 0.75, 8, 4)]) {
				var outer = new Sprite(), holder = new Sprite(), one = new Quad(16, 8, 0xFFFFFF);
				outer.transformationMatrix = within;
				holder.transformationMatrix = at;
				one.x = 2;
				one.y = 4;
				one.nativeResolution = true;
				holder.addChild(one);
				outer.addChild(holder);
				rig.runtime.stage.addChild(outer);
				var should = rig.drawScreen(host);
				Assert.isFalse(PageAudit.unlike(should, rig.drawScreen(host)) != null);
				for (scale in [1, 0.5, 0.75]) for (mode in [OFF, FXAA(HIGH), SMAA(HIGH), MSAA(4)]) {
					rig.runtime.renderScale = scale;
					rig.runtime.antialiasMode = mode;
					var wrong = PageAudit.unlike(rig.drawScreen(host), should, 2);
					Assert.isNull(wrong, '$named in $within on $host, at $scale with $mode: $wrong');
				}
				rig.runtime.renderScale = 1;
				rig.runtime.antialiasMode = OFF;
				outer.dispose();
			}
		Assert.equals(0, rig.error());
		rig.dispose();
	}
}
