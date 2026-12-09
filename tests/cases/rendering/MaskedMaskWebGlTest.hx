package cases.rendering;

import gx.display.BlendMode;
import gx.display.CacheMode;
import gx.display.DisplayObject;
import gx.display.Quad;
import gx.display.Sprite;
import gx.filters.ColorMatrixFilter;
import gx.math.Rectangle;
import support.GlRig;
import support.Lot;
import utest.Assert;
import utest.Test;

/**
 * Of a mask that is masked itself only what that shows counts, however deep that goes, and so it is with any part of a mask.
 * All of it counted, and what a mask is masked by as well if it was in it. What the pointer hits is what is seen.
 */
class MaskedMaskWebGlTest extends Test {
	static inline final SIZE = 40;
	static inline final CONTENT = 0x3080F0;
	static inline final BLENDED = 3;

	var rig:Null<GlRig>;
	var stage:Sprite;
	var lot:Lot;

	function setup():Void {
		rig = GlRig.open(0, "webgl2", SIZE);
		if (rig != null) rig.runtime.stage.addChild(stage = new Sprite());
	}

	function teardown():Void {
		if (rig == null) return;
		Assert.equals(0, rig.error());
		stage.dispose();
		rig.dispose();
	}

	/** Its own mask in it, beside it, or nowhere. */
	public function testAMaskOfAMask():Void {
		if (none()) return;
		for (where in 0...3) for (parts in [1, 2]) {
			var mask = new Sprite(), second = new Sprite();
			mask.addChild(quad(2, 3, 30, 10));
			second.addChild(quad(8, 6, 13, 19));
			if (parts == 2) second.addChild(quad(25, 0, 4, 9));
			if (where == 0) mask.addChild(second);
			if (where == 1) stage.addChild(second);
			mask.mask = second;
			seen({made: mask, has: (x, y) -> y >= 3 && y < 13 && x >= 2 && x < 32 && (x >= 8 && y >= 6 && x < 21 || parts == 2 && x >= 25 && x < 29 && y < 9)}, 'where $where, $parts parts');
		}
	}

	/** What isn't on the stage, and is drawn into a texture, is masked the same. */
	public function testOffTheStage():Void {
		if (none()) return;
		for (round in 0...100) {
			lot = new Lot(round);
			var holder = new Sprite(), content = quad(0, 0, SIZE, SIZE, CONTENT), mask = shape(3);
			holder.addChild(quad(0, 0, SIZE, SIZE, 0x202020));
			holder.addChild(content);
			content.mask = mask.made;
			var picture = rig.drawStaged(holder, SIZE, SIZE), wrong = 0;
			for (y in 0...SIZE) for (x in 0...SIZE) if (picture.get(x, y) & 0xFFFFFF != (mask.has(x, y) ? CONTENT : 0x202020)) wrong++;
			Assert.equals(0, wrong, 'round $round: $wrong wrong');
			mask.made.dispose();
			holder.dispose();
		}
	}

	/** Two that are each other's mask: both cut, and it comes to an end. */
	public function testEachOthersMask():Void {
		if (none()) return;
		for (parts in [1, 2]) {
			var one = new Sprite(), other = new Sprite();
			one.addChild(quad(2, 3, 20, 10));
			other.addChild(quad(8, 6, 13, 19));
			if (parts == 2) for (it in [one, other]) it.addChild(quad(30, 30, 3, 3));
			one.mask = other;
			other.mask = one;
			seen({made: one, has: (x, y) -> x >= 8 && y >= 6 && x < 21 && y < 13 || parts == 2 && x >= 30 && y >= 30 && x < 33 && y < 33}, '$parts parts');
		}
	}

	/** Any shape, made of parts that may be masked by any other. */
	public function testAnyShape():Void {
		if (none()) return;
		for (round in 0...400) {
			lot = new Lot(round);
			if (round % 8 != BLENDED) seen(shape(3), 'round $round', round % 8);
		}
	}

	/** Apart from the others, as Vulkan can't draw that blend yet. */
	public function testAnyShapeInABlend():Void {
		if (none()) return;
		for (round in 0...50) {
			lot = new Lot(round);
			seen(shape(3), 'round $round', BLENDED);
		}
	}

	/** Whether `mask` shows just what it should of something, drawn one of eight ways. **/
	function seen(mask:Shape, said:String, way:Int = 0):Void {
		var holder = new Sprite(), group = new Sprite(), content = new Sprite(), wrong = 0, hits = 0, shift = 0, scale = 1;
		content.addChild(quad(0, 0, SIZE, SIZE, CONTENT));
		content.addChild(quad(5, 5, 3, 3, CONTENT));
		group.addChild(content);
		if (mask.made.parent == null) group.addChild(mask.made);
		content.mask = mask.made;
		holder.addChild(quad(0, 0, SIZE, SIZE, 0x202020));
		holder.addChild(group);
		holder.addChild(quad(0, SIZE - 2, SIZE, 2, 0xFF0000));
		switch (way) {
			case 1: group.filter = new ColorMatrixFilter([1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]);
			case 2: group.cacheMode = CacheMode.SOURCE;
			case BLENDED: group.blendMode = BlendMode.HARDLIGHT;
			case 4: group.x = shift = 7;
			case 5: group.scaleX = group.scaleY = scale = 2;
			case 6 | 7:
				// In another mask, that can or can't be a rectangle
				var all = new Sprite();
				all.addChild(quad(-50, -50, 200, 200));
				if (way == 7) all.addChild(quad(0, 0, 1, 1));
				group.addChild(all);
				group.mask = all;
			case _:
		}
		stage.addChild(holder);
		for (frame in 0...2) {
			var picture = rig.drawStaged(stage, SIZE, SIZE);
			for (y in 0...SIZE) for (x in 0...SIZE) {
				var has = x >= shift && mask.has(Std.int((x - shift) / scale), Std.int(y / scale)), color = picture.get(x, y) & 0xFFFFFF;
				if (y >= SIZE - 2 ? color != 0xFF0000 : way == BLENDED ? (color != 0x202020) != has : color != (has ? CONTENT : 0x202020)) wrong++;
				if (frame == 0 && (group.hitTest(x + 0.5, y + 0.5) == null) == has) hits++;
			}
		}
		Assert.equals(0, wrong, '$said, way $way: $wrong wrong');
		Assert.equals(0, hits, '$said, way $way: $hits hit wrong');
		holder.dispose();
		stage.removeChildren();
	}

	function shape(deep:Int):Shape {
		var made = new Sprite(), parts:Array<(Int, Int) -> Bool> = [], left = between(-3, 6), top = between(-3, 6), clip:Rectangle = null, cut:Shape = null;
		made.x = left;
		made.y = top;
		for (_ in 0...between(1, 3)) {
			var part = deep > 0 && often(4) ? shape(deep - 1) : rectangle();
			made.addChild(part.made);
			parts.push(part.has);
		}
		if (often(2)) made.clipRect = clip = new Rectangle(between(0, 8), between(0, 8), between(5, 25), between(5, 25));
		if (deep > 0 && often(5)) {
			cut = often(4) ? rectangle() : shape(deep - 1);
			made.mask = cut.made;
			// Some are in what they mask
			if (often(5)) made.addChildAt(cut.made, between(0, made.numChildren));
		}
		return {made: made, has: (x, y) -> {
			x -= left;
			y -= top;
			if (clip != null && (x < clip.x || y < clip.y || x >= clip.right || y >= clip.bottom)) return false;
			if (cut != null && !cut.has(x, y)) return false;
			for (part in parts) if (part(x, y)) return true;
			return false;
		}};
	}

	function rectangle():Shape {
		var x = between(-4, 22), y = between(-4, 22), width = between(2, 24), height = between(2, 24);
		return {made: quad(x, y, width, height), has: (px, py) -> px >= x && py >= y && px < x + width && py < y + height};
	}

	function between(least:Int, most:Int):Int return least + lot.below(most - least + 1);

	function often(inTen:Int):Bool return lot.below(10) < inTen;

	function none():Bool {
		if (rig == null) Assert.pass();
		return rig == null;
	}

	static function quad(x:Float, y:Float, width:Float, height:Float, color:Int = 0xFFFFFF):Quad {
		var made = new Quad(width, height, color);
		made.x = x;
		made.y = y;
		return made;
	}
}

/** Something to mask with, and which pixels it has. */
private typedef Shape = {
	final made:DisplayObject;
	final has:(x:Int, y:Int) -> Bool;
}
