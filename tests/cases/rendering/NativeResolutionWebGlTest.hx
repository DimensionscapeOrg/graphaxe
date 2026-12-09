package cases.rendering;

import gx.display.Quad;
import gx.display.Sprite;
import gx.filters.ColorMatrixFilter;
import gx.math.Matrix;
import gx.math.Rectangle;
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

	/** What cuts its holder cuts it as well, as finely as it is drawn: it was seen past the edge of a list, and outside a mask. */
	public function testWhateverCutsIt():Void {
		var rig = GlRig.READS_SCREEN ? GlRig.open(0, "webgl2", SIZE) : null;
		if (rig == null) {
			Assert.pass();
			return;
		}
		function shape(parts:Array<Array<Float>>):Sprite {
			var made = new Sprite();
			for (part in parts) made.addChild(quad(part[0], part[1], part[2], part[3], 0xFFFFFF));
			return made;
		}
		var cutters:Map<String, Sprite->Void> = [
			"a clip" => it -> it.clipRect = new Rectangle(9, 7, 21, 30),
			"a clip that all is in" => it -> it.clipRect = new Rectangle(-1, -1, 200, 200),
			"a clip that none is in" => it -> it.clipRect = new Rectangle(100, 0, 10, 10),
			"a rectangle" => it -> it.mask = quad(9, 7, 21, 30, 0),
			"a shape" => it -> it.mask = shape([[5, 5, 9, 40], [20, 3, 11, 22]]),
			"a turned one" => it -> {
				var mask = quad(0, 0, 40, 20, 0);
				mask.x = 30;
				mask.rotation = 0.6;
				it.mask = mask;
			},
			"a masked shape" => it -> {
				it.mask = shape([[5, 5, 9, 40], [20, 3, 11, 22]]);
				it.mask.mask = shape([[0, 12, 25, 8], [22, 0, 3, 30]]);
			},
			"a clip and a shape" => it -> {
				it.clipRect = new Rectangle(9, 7, 17, 13);
				it.mask = shape([[5, 5, 9, 40], [20, 3, 11, 22]]);
			}
		];
		var names = [for (name in cutters.keys()) name];
		names.sort(Reflect.compare);
		for (first in names) for (second in ["nothing"].concat(names)) for (host in [new Matrix(), new Matrix(0.75, 0, 0, 0.75, 8, 4)]) {
			// Two under both cutters, one under the first, one under none and one under both again
			var outer = new Sprite(), inner = new Sprite();
			outer.x = 6;
			inner.x = 1;
			inner.y = 3;
			outer.scaleX = outer.scaleY = 1.25;
			for (at in 0...2) inner.addChild(quad(2 + at * 6, 4 + at * 14, 30, 12, 0xFF4020 + at * 0x90));
			outer.addChild(inner);
			outer.addChild(quad(24, 1, 8, 40, 0x40FF20));
			var last = new Sprite();
			last.addChild(quad(0, 38, 40, 5, 0xF0F0F0));
			outer.addChild(last);
			cutters[first](outer);
			if (cutters.exists(second)) for (it in [inner, last]) cutters[second](it);
			for (it in [inner.getChildAt(0), inner.getChildAt(1), outer.getChildAt(1), last.getChildAt(0)]) it.nativeResolution = true;
			var free = quad(0, 50, 64, 6, 0x2040FF);
			free.nativeResolution = true;
			rig.runtime.stage.addChild(outer);
			rig.runtime.stage.addChild(free);
			var should = rig.drawScreen(host);
			Assert.equals(first != "a clip that none is in", [for (y in 0...37) for (x in 0...SIZE) if (should.get(x, y) != should.get(0, 0)) x].length > 0);
			for (scale in [1, 0.5, 0.75]) for (mode in [OFF, FXAA(HIGH), SMAA(HIGH), MSAA(4)]) {
				rig.runtime.renderScale = scale;
				rig.runtime.antialiasMode = mode;
				var wrong = PageAudit.unlike(rig.drawScreen(host), should, 2);
				Assert.isNull(wrong, '$first, and in it $second, on $host, at $scale with $mode: $wrong');
			}
			rig.runtime.renderScale = 1;
			rig.runtime.antialiasMode = OFF;
			outer.dispose();
			free.removeFromParent();
			free.dispose();
		}
		Assert.equals(0, rig.error());
		rig.dispose();
	}

	/** A long list of names under one clip rectangle is still one draw. */
	public function testAListIsOneDraw():Void {
		var rig = GlRig.READS_SCREEN ? GlRig.open(0, "webgl2", SIZE) : null;
		if (rig == null) {
			Assert.pass();
			return;
		}
		var list = new Sprite();
		list.clipRect = new Rectangle(4, 4, 40, 40);
		for (at in 0...30) {
			var row = new Sprite();
			row.y = at * 3;
			row.addChild(quad(0, 0, 60, 2, 0xFFFFFF));
			row.nativeResolution = true;
			list.addChild(row);
		}
		rig.runtime.stage.addChild(list);
		rig.runtime.renderScale = 0.5;
		rig.drawScreen();
		// And the smaller stage, which is empty, put on the screen
		Assert.equals(2, rig.staged.drawCalls);
		list.dispose();
		rig.dispose();
	}

	static function quad(x:Float, y:Float, width:Float, height:Float, color:Int):Quad {
		var made = new Quad(width, height, color);
		made.x = x;
		made.y = y;
		return made;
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
