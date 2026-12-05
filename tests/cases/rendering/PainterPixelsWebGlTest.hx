package cases.rendering;

import gx.display.BlendMode;
import gx.display.CacheMode;
import gx.display.DisplayObject;
import gx.display.Image;
import gx.display.MeshBatch;
import gx.display.Quad;
import gx.display.QuadSection;
import gx.display.Sprite;
import gx.filters.ColorMatrixFilter;
import gx.math.Rectangle;
import gx.textures.RenderTexture;
import gx.textures.Texture;
import gx.textures.TextureArrayFamily;
import gx.textures.TextureSmoothing;
import support.GlRig;
import support.HandDrawn;
import support.Lot;
import support.PageAudit;
import support.PictureFixture;
import utest.Assert;
import utest.Test;

/**
 * What isn't simply put in a batch, against pictures worked out by hand: masks in masks, clips, flattened things, filters,
 * caches, blends that read what is under them, 3D, and textures drawn into, all amid things that do share draws.
 */
class PainterPixelsWebGlTest extends Test {
	static inline final SIZE = 48;
	/** Room for what is left of or above where its holder is, on a layer. **/
	static inline final EDGE = 8;

	var rig:GlRig;
	var lot:Lot;
	var about:Array<String>;
	/** To be done once all is on the stage. **/
	var later:Array<Void->Void>;
	var made:Array<{function dispose():Void;}>;
	/** Pictures to mask with, clear round their edge: the first twenty by themselves, which are more than a draw can have, and four in two arrays. **/
	var cuts:Array<{art:PictureFixture, texture:Texture}>;

	public function testMasksAndClips():Void {
		scenes([() -> 0, () -> 1, () -> 6, () -> 0]);
	}

	public function testFlattened():Void {
		scenes([() -> 2]);
	}

	public function testFilters():Void {
		scenes([() -> 3]);
	}

	public function testBackdropBlends():Void {
		scenes([() -> 4]);
	}

	public function testCaches():Void {
		scenes([() -> 5]);
	}

	public function testThreeDimensions():Void {
		scenes([() -> 7]);
	}

	public function testTexturesDrawnInto():Void {
		scenes([() -> 8]);
	}

	public function testAllOfThem():Void {
		scenes([() -> lot.below(9)]);
	}

	function scenes(kinds:Array<Void->Int>):Void {
		for (api in ["webgl2", "webgl"]) {
			rig = GlRig.open(0, api, SIZE);
			if (rig == null) {
				Assert.pass();
				continue;
			}
			var families = [for (i in 0...2) new TextureArrayFamily("cuts " + i)];
			cuts = [for (i in 0...24) {
				var art = PictureFixture.numbered(7, 8, new Rectangle(1, 2, 5, 4), i % 6 + 1);
				{art: art, texture: art.texture()};
			}];
			for (i in 20...24) families[i & 1].addTexture(cuts[i].texture);
			for (round in 0...25) one(kinds, api, round);
			for (family in families) family.dispose();
			for (cut in cuts) cut.texture.dispose();
			rig.dispose();
		}
	}

	function one(kinds:Array<Void->Int>, api:String, round:Int):Void {
		lot = new Lot(round + 1);
		later = [];
		about = [];
		made = [];
		var hand = new HandDrawn(SIZE, SIZE, 0x405060), scene = new Sprite();
		rig.runtime.stage.addChild(scene);
		for (_ in 0...2 + lot.below(3)) {
			scene.addChild(quad(hand, 0, 0, false));
			scene.addChild(unusual(lot.pick(kinds)(), hand, 0, 0, 0));
		}
		scene.addChild(quad(hand, 0, 0, false));
		for (act in later) act();
		// Again, for what is kept from one frame to the next
		for (time in 0...3) {
			var wrong = PageAudit.unlike(rig.drawStaged(scene, SIZE, SIZE, 0x405060), hand.picture, 5);
			Assert.isNull(wrong, '$api, round $round, time $time: $wrong $about');
			if (wrong != null) break;
		}
		Assert.equals(0, rig.error());
		scene.dispose();
		for (one in made) one.dispose();
	}

	function unusual(kind:Int, hand:HandDrawn, x:Int, y:Int, depth:Int):DisplayObject {
		var holder = new Sprite(), left = lot.below(20) - 4, top = lot.below(20) - 4;
		holder.x = left;
		holder.y = top;
		x += left;
		y += top;
		about.push('$kind');
		switch (kind) {
			case 0: // masked, by all sorts of things
				if (lot.chance(2)) {
					var shape = new Sprite(), shown = new Map<Int, Bool>();
					for (_ in 0...lot.pick([1, 2, 3, 25])) {
						var cut = lot.pick(lot.chance(2) ? cuts : cuts.slice(20)), left = lot.below(26), top = lot.below(26), image = new Image(cut.texture);
						image.textureSmoothing = TextureSmoothing.NONE;
						image.x = left;
						image.y = top;
						shape.addChild(image);
						for (py in 0...8) for (px in 0...7) if (cut.art.get(px, py) & 0xFF000000 != 0) shown.set((top + py) * 64 + left + px, true);
					}
					// A quad among them is drawn by another shader
					if (lot.chance(3)) {
						shape.addChildAt(new Quad(9, 4), lot.below(shape.numChildren + 1));
						for (py in 0...4) for (px in 0...9) shown.set(py * 64 + px, true);
					}
					holder.addChild(shape);
					holder.mask = shape;
					about.push('pictures ${shape.numChildren}');
					hand.within((px, py) -> px >= x && py >= y && px < x + 64 && shown.exists((py - y) * 64 + px - x), () -> fill(holder, hand, x, y, depth, false));
					return holder;
				}
				var shape = lot.below(5), at = [lot.below(12), lot.below(12), 2 * (1 + lot.below(10)), 1 + lot.below(20)], mask:DisplayObject, more:Array<Int> = null;
				switch (shape) {
					case 0: mask = new Quad(at[2], at[3]);
					case 1:
						var half = new QuadSection(at[2], at[3]);
						half.ratio = 0.5;
						mask = half;
					case 2:
						var two = new Sprite(), second = new Quad(6, 8);
						more = [at[0] + 9, at[1] + 3, 6, 8];
						second.x = 9;
						second.y = 3;
						two.addChild(new Quad(at[2], at[3]));
						two.addChild(second);
						mask = two;
					case 3:
						var one = new Sprite();
						one.addChild(new Quad(at[2], at[3]));
						one.clipRect = new Rectangle(0, 1, 5, 30);
						mask = one;
						at = [at[0], at[1] + 1, at[2] < 5 ? at[2] : 5, at[3] - 1];
					default:
						var turned = new Quad(at[3], at[2]);
						turned.rotation = Math.PI / 2;
						mask = turned;
				}
				// Turned, it lies to the left of where it is
				mask.x = shape == 4 ? at[0] + at[2] : at[0];
				mask.y = shape == 3 ? at[1] - 1 : at[1];
				// The half of a section that is drawn is the right one
				if (shape == 1) at = [at[0] + (at[2] >> 1), at[1], at[2] >> 1, at[3]];
				holder.addChild(mask);
				holder.mask = mask;
				hand.within((px, py) -> has(at, px - x, py - y) || (more != null && has(more, px - x, py - y)), () -> fill(holder, hand, x, y, depth, false));
			case 1: // clipped
				var at = [lot.below(12), lot.below(12), 1 + lot.below(20), 1 + lot.below(20)];
				holder.clipRect = new Rectangle(at[0], at[1], at[2], at[3]);
				hand.within((px, py) -> has(at, px - x, py - y), () -> fill(holder, hand, x, y, depth, false));
			case 2: // flattened, so that what changes later isn't seen
				var layer = new HandDrawn(SIZE + 2 * EDGE, SIZE + 2 * EDGE);
				fill(holder, layer, EDGE, EDGE, 2, true);
				look(holder);
				hand.stamp(layer, x - EDGE, y - EDGE, holder.alpha, holder.blendMode);
				later.push(() -> {
					holder.flatten();
					holder.addChild(new Quad(30, 30, 0x00FFFF));
				});
			case 3: // through a filter: blue for red, and red for blue
				var layer = new HandDrawn(SIZE + 2 * EDGE, SIZE + 2 * EDGE), clip = lot.chance(3) ? [2, 3, 9, 8] : null;
				if (clip != null) {
					holder.clipRect = new Rectangle(clip[0], clip[1], clip[2], clip[3]);
					layer.inside = (px, py) -> has(clip, px - EDGE, py - EDGE);
				}
				fill(holder, layer, EDGE, EDGE, 2, true);
				var outer = whole(holder);
				holder.blendMode = pick();
				holder.filter = new ColorMatrixFilter([0, 0, 1, 0, 0, 1, 0, 0, 1, 0, 0, 0, 0, 0, 0, 1]);
				hand.stamp(layer, x - EDGE, y - EDGE, outer.alpha, holder.blendMode, color -> (color & 0xFF00FF00) | ((color >> 16) & 255) | ((color & 255) << 16));
				return outer;
			case 4 | 5: // a blend that reads what is there, and one that is kept drawn
				var layer = new HandDrawn(SIZE + 2 * EDGE, SIZE + 2 * EDGE);
				fill(holder, layer, EDGE, EDGE, 2, true);
				var outer = whole(holder);
				holder.blendMode = lot.pick([BlendMode.OVERLAY, BlendMode.HARDLIGHT, BlendMode.DIFFERENCE, BlendMode.EXCLUSION, BlendMode.INVERT, BlendMode.COLOR_DODGE, BlendMode.COLOR_BURN]);
				if (kind == 5) {
					holder.cacheMode = CacheMode.SOURCE;
					holder.cacheClipsToTarget = lot.chance(2);
				}
				hand.stamp(layer, x - EDGE, y - EDGE, outer.alpha, holder.blendMode);
				return outer;
			case 6: // a mesh drawn by itself
				var mesh = new MeshBatch();
				look(mesh);
				for (_ in 0...1 + lot.below(5)) {
					var at = [lot.below(12), lot.below(12), 1 + lot.below(9), 1 + lot.below(9)], one = new Quad(at[2], at[3], lot.below(0x1000000));
					one.x = at[0];
					one.y = at[1];
					one.blendMode = mesh.blendMode;
					mesh.addMesh(one, one.getLocalMatrix());
					hand.rect(x + at[0], y + at[1], at[2], at[3], (_, _) -> 0xFFFFFFFF, one.color, mesh.alpha, mesh.blendMode);
					one.dispose();
				}
				mesh.batchable = false;
				holder.addChild(mesh);
			case 7: // nearer, so twice as large about the middle of the stage
				holder.x = holder.y = 0;
				holder.focalLength = 100;
				holder.z = 50;
				var one = new Quad(1 + lot.below(9), 1 + lot.below(9), lot.below(0x1000000)), art = PictureFixture.numbered(5, 7), picture = new Image(art.texture());
				made.push(picture.texture);
				picture.textureSmoothing = TextureSmoothing.NONE;
				var seen = PageAudit.argb(art), middle = SIZE >> 1;
				for (thing in [(one : Quad), picture]) {
					thing.x = 12 + lot.below(20);
					thing.y = 12 + lot.below(20);
					thing.alpha = lot.chance(2) ? 1 : 0.5;
					holder.addChild(thing);
					var width = thing == one ? Std.int(one.width) : 5, height = thing == one ? Std.int(one.height) : 7;
					hand.rect(middle + (Std.int(thing.x) - middle) * 2, middle + (Std.int(thing.y) - middle) * 2, width * 2, height * 2,
						(px, py) -> thing == one ? 0xFFFFFFFF : seen.get(px >> 1, py >> 1), thing == one ? one.color : 0xFFFFFF, thing.alpha, NORMAL);
				}
			default: // a texture drawn into, one thing at a time or in one go, and over what it had
				var layer = new HandDrawn(16, 12), into = new RenderTexture(rig.runtime, 16, 12, true, true, 1), parts = new Array<DisplayObject>();
				made.push(into);
				var image = new Image(into);
				image.textureSmoothing = TextureSmoothing.NONE;
				look(image);
				// One that fills it needs no clearing first
				if (lot.chance(2)) {
					parts.push(new Quad(16, 12, 0x808000));
					layer.rect(0, 0, 16, 12, (_, _) -> 0xFFFFFFFF, 0x808000, 1, NORMAL);
				}
				for (_ in 0...3) parts.push(quad(layer, 0, 0, true, 14));
				var bundled = lot.chance(2);
				later.push(() -> {
					into.draw(new Quad(16, 12, 0xFF00FF));
					if (bundled) into.drawBundled(() -> for (part in parts) into.draw(part));
					else for (i in 0...parts.length) into.draw(parts[i], null, 1, i == 0);
					for (part in parts) part.dispose();
				});
				holder.addChild(image);
				hand.stamp(layer, x, y, image.alpha, image.blendMode);
		}
		return holder;
	}

	function fill(holder:Sprite, hand:HandDrawn, x:Int, y:Int, depth:Int, opaque:Bool):Void {
		for (_ in 0...1 + lot.below(3)) holder.addChild(quad(hand, x, y, opaque));
		if (depth < 2 && lot.chance(2)) holder.addChild(unusual(lot.pick([0, 1, 0, 6]), hand, x, y, depth + 1));
	}

	function quad(hand:HandDrawn, x:Int, y:Int, opaque:Bool, most:Int = 24):Quad {
		var made = new Quad(1 + lot.below(most), 1 + lot.below(most), lot.below(0x1000000));
		made.x = lot.below(most) - 2;
		made.y = lot.below(most) - 2;
		if (!opaque) look(made);
		hand.rect(x + Std.int(made.x), y + Std.int(made.y), Std.int(made.width), Std.int(made.height), (_, _) -> 0xFFFFFFFF, made.color, made.alpha, made.blendMode);
		return made;
	}

	function look(node:DisplayObject):Void {
		node.alpha = lot.chance(2) ? 1 : 0.6;
		node.blendMode = pick();
	}

	function pick():BlendMode return lot.chance(2) ? BlendMode.NORMAL : lot.pick([BlendMode.ADD, BlendMode.MULTIPLY, BlendMode.SCREEN, BlendMode.SUBTRACT]);

	/** A thing's own alpha is that of each of its children. Of one round it, a filter's result is drawn with it as a whole. **/
	function whole(holder:Sprite):Sprite {
		var outer = new Sprite();
		outer.alpha = lot.chance(2) ? 1 : 0.5;
		outer.addChild(holder);
		return outer;
	}

	static inline function has(at:Array<Int>, x:Int, y:Int):Bool return x >= at[0] && y >= at[1] && x < at[0] + at[2] && y < at[1] + at[3];
}
