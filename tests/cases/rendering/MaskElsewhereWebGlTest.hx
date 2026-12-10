package cases.rendering;

import gx.display.CacheMode;
import gx.display.DisplayObject;
import gx.display.Quad;
import gx.display.Sprite;
import gx.math.Rectangle;
import support.GlRig;
import support.PageAudit;
import support.PictureFixture;
import utest.Assert;
import utest.Test;

/**
 * A mask need not be where what it masks is: it can be anywhere on the stage, or nowhere. When it changes, or something in it
 * does, that is seen all the same, where what it masks is kept drawn and where frames in which nothing changed are skipped.
 */
@:access(gx.display.Stage)
class MaskElsewhereWebGlTest extends Test {
	static inline final SIZE = 40;

	public function testAChangeOfAMask():Void {
		var rig = GlRig.open(0, "webgl2", SIZE);
		if (rig == null) {
			Assert.pass();
			return;
		}
		var stage = new Sprite();
		rig.runtime.stage.addChild(stage);
		for (where in ["nowhere", "on the stage", "in something on the stage", "in what is kept", "in what it masks", "in another mask"]) for (parts in 0...3) for (kept in 0...3) for (deep in [false, true]) {
			var holder = new Sprite(), group = new Sprite(), content = new Sprite(), mask = maskOf(parts), beside = new Sprite();
			content.addChild(quad(0, 0, SIZE, SIZE, 0x3080F0));
			content.addChild(quad(6, 6, 9, 9, 0xF0C010));
			group.addChild(quad(0, 0, SIZE, SIZE, 0x202020));
			group.addChild(content);
			beside.addChild(quad(1, 1, 2, 2, 0xFF00FF));
			holder.addChild(group);
			holder.addChild(beside);
			switch (where) {
				case "on the stage": stage.addChild(mask);
				case "in something on the stage": beside.addChild(mask);
				case "in what is kept": group.addChild(mask);
				case "in what it masks": content.addChild(mask);
				case "in another mask":
					var other = new Sprite(), masked = quad(30, 30, 10, 10, 0x00FF00);
					other.addChild(quad(30, 30, 5, 5));
					other.addChild(mask);
					masked.mask = other;
					holder.addChild(masked);
				case _:
			}
			if (deep) {
				// The mask is masked itself, by the one that changes
				var outer = new Sprite();
				outer.addChild(quad(0, 0, 38, 38));
				outer.addChild(quad(38, 38, 1, 1));
				outer.mask = mask;
				content.mask = outer;
			} else content.mask = mask;
			if (kept > 0) (kept == 1 ? group : holder).cacheMode = CacheMode.SOURCE;
			stage.addChild(holder);

			var parted = Std.downcast(mask, Sprite), said = '$where, $parts parts, ${["not kept", "kept", "kept in more"][kept]}, ${deep ? "a mask of a mask" : "a mask"}';
			var changes:Array<{name:String, how:() -> Void}> = [
				{name: "moved", how: () -> mask.x += 7},
				{name: "scaled", how: () -> mask.scaleY = 1.5},
				{name: "clipped", how: () -> mask.clipRect = new Rectangle(3, 3, 14, 12)},
				{name: "hidden", how: () -> mask.visible = false},
				{name: "shown", how: () -> mask.visible = true}
			];
			if (parts > 0) changes = changes.concat([
				{name: "a part moved", how: () -> parted.getChildAt(0).y += 5},
				{name: "a part more", how: () -> parted.addChild(quad(10, 1, 6, 13))},
				{name: "a part moved in it", how: () -> cast(parted.getChildAt(parted.numChildren - 1), Quad).x -= 4},
				{name: "a part less", how: () -> parted.removeChildAt(0, true)}
			]);
			var last = rig.drawStaged(stage, SIZE, SIZE);
			rig.runtime.render();
			for (change in changes) {
				Assert.isFalse(rig.runtime.stage._renderDirty);
				change.how();
				// What `skipUnchangedFrames` goes by
				Assert.isTrue(rig.runtime.stage._renderDirty, '$said, ${change.name}: a frame is drawn');
				rig.runtime.render();
				var is = rig.drawStaged(stage, SIZE, SIZE);
				group.cacheMode = holder.cacheMode = CacheMode.NONE;
				var should = rig.drawStaged(stage, SIZE, SIZE);
				if (kept > 0) (kept == 1 ? group : holder).cacheMode = CacheMode.SOURCE;
				var wrong = PageAudit.unlike(is, should, 2);
				Assert.isNull(wrong, '$said, ${change.name}: $wrong');
				Assert.isTrue(PageAudit.unlike(is, last) != null, '$said, ${change.name}: is seen');
				last = rig.drawStaged(stage, SIZE, SIZE);
				rig.runtime.render();
			}
			content.mask = null;
			mask.dispose();
			holder.dispose();
			stage.removeChildren();
		}
		Assert.equals(0, rig.error());
		stage.dispose();
		rig.dispose();
	}

	static function maskOf(parts:Int):DisplayObject {
		if (parts == 0) return quad(4, 5, 20, 16);
		var made = new Sprite();
		for (at in 0...parts) made.addChild(quad(4 + at * 12, 5 + at * 9, 11, 12));
		return made;
	}

	static function quad(x:Float, y:Float, width:Float, height:Float, color:Int = 0xFFFFFF):Quad {
		var made = new Quad(width, height, color);
		made.x = x;
		made.y = y;
		return made;
	}
}
