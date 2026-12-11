package cases.rendering;

import gx.display.CacheMode;
import gx.display.Image;
import gx.display.Quad;
import gx.display.Sprite;
import gx.math.Rectangle;
import gx.textures.Texture;
import gx.textures.TextureArrayFamily;
import gx.textures.TextureSmoothing;
import support.GlRig;
import support.PictureFixture;
import utest.Assert;
import utest.Test;

/** What is masked is seen where the mask itself would be, whatever that is made of: pictures alone, of arrays, more than there are slots, or one of them kept drawn. */
class MaskShapesWebGlTest extends Test {
	static inline final SIZE = 64;
	/** From here on they are in arrays, two in each. */
	static inline final IN_ARRAYS = 40;

	var pictures:Array<Texture>;

	public function testWhateverItIsMadeOf():Void {
		var rig = GlRig.open();
		if (rig == null) {
			Assert.pass();
			return;
		}
		pictures = [for (index in 0...IN_ARRAYS + 4) PictureFixture.numbered(8, 8, new Rectangle(1, 1, 5, 6), index % 5 + 1).texture()];
		if (rig.context.supportsTextureArrays()) {
			var families = [for (index in 0...2) new TextureArrayFamily("MaskShapes " + index)];
			for (index in 0...4) families[index >> 1].addTexture(pictures[IN_ARRAYS + index]);
		}
		var wrong = [];
		for (of in [[0], [40], [0, 1], [40, 41], [40, 42], [0, 40], [40, 0], [for (index in 0...40) index]])
			for (kept in -1...(of.length < 2 ? of.length : 2)) for (nested in [false, true]) {
				var alone = shape(of, -1), masked = new Sprite(), mask = shape(of, kept), scene = masked;
				rig.runtime.stage.addChild(alone);
				var wanted = rig.drawStaged(alone, SIZE, SIZE);
				alone.dispose();
				masked.addChild(new Quad(SIZE, SIZE, 0x00FF00));
				masked.addChild(mask);
				masked.mask = mask;
				if (nested) {
					// In a mask that isn't a rectangle and leaves everything
					var wide = new Quad(200, 200);
					wide.rotation = 0.5;
					wide.x = 20;
					wide.y = -90;
					scene = new Sprite();
					scene.addChild(masked);
					scene.addChild(wide);
					scene.mask = wide;
				}
				rig.runtime.stage.addChild(scene);
				for (frame in 0...2) {
					var seen = rig.drawStaged(scene, SIZE, SIZE), missing = 0, extra = 0;
					for (y in 0...SIZE) for (x in 0...SIZE) {
						var inside = wanted.get(x, y) & 0xFFFFFF != 0, color = seen.get(x, y) & 0xFFFFFF;
						if (inside && color != 0x00FF00) missing++;
						if (!inside && color != 0) extra++;
					}
					if (missing + extra > 0) wrong.push('${of.length} from ${of[0]}, kept $kept, nested $nested, frame $frame: $missing missing, $extra more');
				}
				scene.dispose();
			}
		Assert.same([], wrong, wrong.join("\n"));
		Assert.equals(0, rig.error());
		for (picture in pictures) picture.dispose();
		rig.dispose();
	}

	/** Between pixels too: nothing is lost at the edges. The mask is of two, so it isn't cut out as a rectangle. */
	public function testBetweenPixels():Void {
		var wrong = [];
		inBetween((x, y, width, height, content, rig) -> {
			var alone = halves(x, y, width, height), wanted = rig.draw(alone, SIZE, SIZE), mask = halves(x, y, width, height);
			alone.dispose();
			content.addChild(mask);
			content.mask = mask;
			var seen = rig.draw(content, SIZE, SIZE);
			for (at in 0...SIZE * SIZE) if ((wanted.get(at % SIZE, Std.int(at / SIZE)) & 0xFFFFFF != 0) != (seen.get(at % SIZE, Std.int(at / SIZE)) & 0xFFFFFF != 0)) {
				wrong.push('$x, $y, $width by $height: ${at % SIZE}, ${Std.int(at / SIZE)}');
				break;
			}
		});
		Assert.same([], wrong, wrong.join("\n"));
	}

	/** A clip shows every pixel that has some of it in it, and no other. */
	public function testAClipBetweenPixels():Void {
		var wrong = [];
		inBetween((x, y, width, height, content, rig) -> {
			content.clipRect = new Rectangle(x, y, width, height);
			var seen = rig.draw(content, SIZE, SIZE), left = SIZE, top = SIZE, right = 0, bottom = 0;
			for (py in 0...SIZE) for (px in 0...SIZE) if (seen.get(px, py) & 0xFFFFFF != 0) {
				if (px < left) left = px;
				if (py < top) top = py;
				if (px >= right) right = px + 1;
				if (py >= bottom) bottom = py + 1;
			}
			var is = '$left to $right, $top to $bottom', should = '${Math.floor(x)} to ${Math.ceil(x + width)}, ${Math.floor(y)} to ${Math.ceil(y + height)}';
			if (is != should) wrong.push('$x, $y, $width by $height: $is, not $should');
		});
		Assert.same([], wrong, wrong.join("\n"));
	}

	/** A clip that is to have no end on some of its sides, as one is made with a huge number, cuts at the others alone. */
	public function testAClipWithoutAnEnd():Void {
		var rig = GlRig.open(), wrong = [];
		if (rig == null) return;
		for (far in [1e6, 2147483647, 3e9, 1e12, 1e30]) for (inAnother in [false, true]) for (clip in [
			{of: [0, 0, far, 30], shows: [0, 0, SIZE, 30]},
			{of: [0, 0, far, far], shows: [0, 0, SIZE, SIZE]},
			{of: [5, 7, far, far], shows: [5, 7, SIZE, SIZE]},
			{of: [-far, -far, 2 * far, 2 * far], shows: [0, 0, SIZE, SIZE]},
			{of: [-far, 7, 2 * far, 12], shows: [0, 7, SIZE, 19]},
			{of: [far, 0, 20, 20], shows: [0, 0, 0, 0]},
			{of: [-far, -far, 20, 20], shows: [0, 0, 0, 0]}
		]) {
			var content = new Sprite(), holder = new Sprite(), to = clip.shows;
			content.addChild(new Quad(SIZE, SIZE, 0x00FF00));
			content.clipRect = new Rectangle(clip.of[0], clip.of[1], clip.of[2], clip.of[3]);
			holder.addChild(content);
			if (inAnother) holder.clipRect = new Rectangle(0, 0, SIZE - 4, SIZE - 4);
			var seen = rig.draw(holder, SIZE, SIZE), end = inAnother ? SIZE - 4 : SIZE, more = 0, missing = 0;
			for (y in 0...SIZE) for (x in 0...SIZE) {
				var is = seen.get(x, y) & 0xFFFFFF != 0, should = x >= to[0] && y >= to[1] && x < to[2] && y < to[3] && x < end && y < end;
				if (is && !should) more++;
				if (should && !is) missing++;
			}
			if (more + missing > 0) wrong.push('${clip.of}, in another: $inAnother: $missing missing, $more more');
			holder.dispose();
		}
		Assert.equals(0, rig.error());
		Assert.same([], wrong, wrong.join("\n"));
		rig.dispose();
	}

	static function inBetween(check:(x:Float, y:Float, width:Float, height:Float, content:Sprite, GlRig) -> Void):Void {
		var rig = GlRig.open();
		if (rig == null) return;
		for (x in [5, 5.25, 5.75]) for (y in [7, 7.25, 7.75]) for (width in [20, 20.25, 20.75]) for (height in [12, 12.25, 12.75]) {
			var content = new Sprite();
			content.addChild(new Quad(SIZE, SIZE, 0x00FF00));
			check(x, y, width, height, content, rig);
			content.dispose();
		}
		Assert.equals(0, rig.error());
		rig.dispose();
	}

	static function halves(x:Float, y:Float, width:Float, height:Float):Sprite {
		var both = new Sprite(), upper = new Quad(width, 6), lower = new Quad(8, height);
		both.addChild(upper);
		both.addChild(lower);
		upper.x = lower.x = x;
		upper.y = lower.y = y;
		return both;
	}

	function shape(of:Array<Int>, kept:Int):Sprite {
		var all = new Sprite();
		for (index => which in of) {
			var one = new Image(pictures[which]);
			one.textureSmoothing = TextureSmoothing.NONE;
			one.x = 2 + index % 7 * 8;
			one.y = 2 + Std.int(index / 7) * 9;
			if (index == kept) {
				var box = new Sprite();
				box.addChild(one);
				box.cacheMode = CacheMode.SOURCE;
				all.addChild(box);
			} else all.addChild(one);
		}
		return all;
	}
}
