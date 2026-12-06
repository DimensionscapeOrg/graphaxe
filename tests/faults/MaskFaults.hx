package faults;

import gx.display.DisplayObject;
import gx.display.Quad;
import gx.display.Sprite;
import support.GlRig;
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

	static function quad(x:Float, y:Float, width:Float, height:Float, color:Int = 0xFFFFFF):Quad {
		var made = new Quad(width, height, color);
		made.x = x;
		made.y = y;
		return made;
	}
}
