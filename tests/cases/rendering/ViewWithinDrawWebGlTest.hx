package cases.rendering;

import gx.display.DisplayObject;
import gx.display.Quad;
import gx.display.RenderView;
import gx.display.Sprite;
import gx.math.Rectangle;
import gx.textures.RenderTexture;
import support.GlRig;
import support.PictureFixture;
import utest.Assert;
import utest.Test;

/**
 * A view that hasn't drawn what is in it yet does that when it is met, in the middle of what it is in: always with Vulkan, and
 * with OpenGL when it wasn't drawn before the frame, as in a `RenderTexture`. What it is in goes on as it was, and looks as it
 * does with a plain quad in the place of the view. What followed one under a mask was missing.
 */
class ViewWithinDrawWebGlTest extends Test {
	static inline final SIZE = 64;
	static inline final COLOR = 0xEE6633;

	var rig:Null<GlRig>;

	function setup():Void rig = GlRig.open(0, "webgl2", SIZE);

	function teardown():Void {
		if (rig == null) return;
		Assert.equals(0, rig.error());
		rig.dispose();
	}

	public function testWhatFollowsIsThere():Void compare(size -> view(size, null));

	/** What draws into yet another texture in the middle of that leaves its own places in the lists of both that wait. */
	public function testWhatFollowsIsThereWithADrawInTheView():Void {
		var texture:RenderTexture = null, inner:Sprite = null;
		if (rig != null) {
			texture = rig.runtime.createRenderTexture(6, 6, true, true, 1);
			inner = new Sprite();
			// Deep enough to go through the places of what it is in the middle of, and with a mask of its own
			var at = inner;
			for (i in 0...6) {
				var next = new Sprite();
				next.x = next.y = 9;
				at.addChild(next);
				at = next;
			}
			at.addChild(new Quad(50, 50, 0x3399FF));
			inner.mask = new Quad(3, 3);
		}
		compare(size -> view(size, () -> {
			rig.runtime.beginRenderTextureBundle(texture, true);
			rig.runtime.drawToRenderTextureBundle(texture, inner);
			rig.runtime.endRenderTextureBundle(texture);
		}));
		if (rig == null) return;
		inner.dispose();
		texture.dispose();
	}

	function view(size:Int, inIt:Null<Void->Void>):DisplayObject {
		var view = new RenderView(size, size, _ -> if (inIt != null) inIt());
		view.clearColor = COLOR;
		view.clearAlpha = 1;
		return view;
	}

	function compare(make:Int->DisplayObject):Void {
		if (rig == null) {
			Assert.pass();
			return;
		}
		var cuts:Array<{name:String, cut:Sprite->Void}> = [
			{name: "nothing", cut: _ -> {}},
			{name: "a clip rectangle", cut: one -> one.clipRect = new Rectangle(4, 4, 30, 24)},
			{name: "a mask", cut: one -> one.mask = placed(new Quad(30, 24), 4, 4)},
			{name: "a turned mask", cut: one -> one.mask = turned()},
			{name: "a mask with one of its own", cut: one -> {
				one.mask = turned();
				one.mask.mask = placed(new Quad(14, 14), 1, 1);
			}},
			{name: "a mask in a mask", cut: one -> {
				one.mask = turned();
				one.getChildAt(0).mask = placed(new Quad(12, 40), 6, 0);
			}}
		];
		for (cut in cuts) for (size in [8, 40]) {
			var expected = drawn(new Quad(size, size, COLOR), cut.cut), actual = drawn(make(size), cut.cut);
			Assert.equals(0, differences(expected, actual), '${cut.name}, a view of $size');
		}
	}

	/** What is masked, with things before it, in it after the view, and after it: some of them only partly on the target, and those are looked at one by one. */
	function drawn(content:DisplayObject, cut:Sprite->Void):PictureFixture {
		var root = new Sprite(), outer = placed(new Sprite(), 5, 3), cutOne = placed(new Sprite(), 4, 6), holder = new Sprite();
		root.addChild(new Quad(SIZE, SIZE, 0x152030));
		root.addChild(outer);
		outer.addChild(cutOne);
		cutOne.addChild(holder);
		holder.addChild(content);
		holder.addChild(placed(new Quad(5, 5, 0xFFDD00), 10, 9));
		cutOne.addChild(placed(new Quad(60, 3, 0x33BB77), 0, 16));
		cut(cutOne);
		for (place in [0, 26, 52]) {
			var group = new Sprite();
			group.addChild(placed(new Quad(5, 5, 0x55CCAA), place - 5, place));
			group.addChild(placed(new Quad(20, 4, 0xCC55AA), place, place + 1));
			outer.addChild(group);
		}
		root.addChild(placed(new Quad(6, 6, 0xFFFFFF), 57, 1));
		rig.runtime.stage.addChild(root);
		var picture = rig.drawStaged(root, SIZE, SIZE);
		root.removeFromParent();
		root.dispose();
		return picture;
	}

	static function placed<T:DisplayObject>(one:T, x:Float, y:Float):T {
		one.x = x;
		one.y = y;
		return one;
	}

	static function turned():DisplayObject {
		var one = placed(new Quad(26, 20), 9, 2);
		one.rotation = 0.4;
		return one;
	}

	static function differences(a:PictureFixture, b:PictureFixture):Int {
		var count = 0;
		for (y in 0...SIZE) for (x in 0...SIZE) if (a.get(x, y) != b.get(x, y)) count++;
		return count;
	}
}
