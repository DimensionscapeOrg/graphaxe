package faults;

import gx.display.BlendMode;
import gx.display.DisplayObject;
import gx.display.Quad;
import gx.display.Sprite;
import gx.filters.ColorMatrixFilter;
import support.GlRig;
import support.PageAudit;
import utest.Assert;
import utest.Test;

/** What is masked is seen where its mask isn't, in a renderer of its own each time. */
class MaskFaults extends Test {
	static inline final SIZE = 48;

	var rig:Null<GlRig>;
	var stage:Sprite;

	function setup():Void {
		rig = GlRig.open(0, "webgl2", SIZE);
		if (rig != null) rig.runtime.stage.addChild(stage = new Sprite());
	}

	function teardown():Void {
		if (rig == null) return;
		stage.dispose();
		rig.dispose();
	}

	function none():Bool {
		if (rig == null) Assert.pass();
		return rig == null;
	}

	/** Of a mask that is masked itself, only what that shows. */
	public function testAMaskOfAMask():Void {
		if (none()) return;
		var mask = new Sprite(), second = quad(8, 6, 13, 19);
		mask.addChild(quad(2, 3, 30, 10));
		mask.addChild(second);
		mask.mask = second;
		masked(mask, (x, y) -> x >= 8 && y >= 6 && x < 21 && y < 13, "");
	}

	function masked(mask:DisplayObject, shows:(Int, Int) -> Bool, said:String):Void {
		var holder = new Sprite(), content = new Sprite(), wrong = 0;
		content.addChild(quad(0, 0, SIZE, SIZE, 0x3080F0));
		holder.addChild(content);
		holder.addChild(mask);
		content.mask = mask;
		stage.addChild(holder);
		var seen = rig.drawStaged(stage, SIZE, SIZE);
		for (y in 0...SIZE) for (x in 0...SIZE) if ((seen.get(x, y) & 0xFFFFFF == 0x3080F0) != shows(x, y)) wrong++;
		Assert.equals(0, wrong, '$wrong wrong $said');
		holder.dispose();
	}

	/** Something filtered, in something whose blend needs what is behind it: it stays where it is, and keeps its size. */
	public function testSomethingFilteredInABlend():Void {
		if (none()) return;
		var pictures = [for (filtered in [false, true]) {
			var holder = new Sprite(), wide = quad(10, 8, 30, 6, 0x808080), one = quad(20, 20, 5, 7, 0xFFFFFF);
			holder.addChild(wide);
			holder.addChild(one);
			holder.blendMode = BlendMode.DIFFERENCE;
			if (filtered) one.filter = new ColorMatrixFilter([1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]);
			stage.addChild(holder);
			var seen = rig.drawStaged(stage, SIZE, SIZE);
			holder.dispose();
			seen;
		}];
		Assert.isNull(PageAudit.unlike(pictures[1], pictures[0], 3));
	}

	static function quad(x:Float, y:Float, width:Float, height:Float, color:Int = 0xFFFFFF):Quad {
		var made = new Quad(width, height, color);
		made.x = x;
		made.y = y;
		return made;
	}
}
