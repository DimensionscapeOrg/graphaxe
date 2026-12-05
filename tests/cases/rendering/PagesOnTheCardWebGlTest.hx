package cases.rendering;

import gx.display.Image;
import gx.display.Sprite;
import gx.textures.Texture;
import gx.textures.TextureOptions;
import gx.textures.TextureTree;
import gx.textures.TextureTreeOptions;
import support.GlRig;
import support.Lot;
import support.PageAudit;
import support.PictureFixture;
import utest.Assert;
import utest.Test;

/** What the card has of a tree's pages is what they are in memory, however much changed between two frames, and no more is sent than that. */
class PagesOnTheCardWebGlTest extends Test {
	static inline final CELL = 18;
	static inline final ACROSS = 8;

	/** Pictures come, change and go for a while, one frame is drawn, and each is looked at. */
	public function testEveryFrameShowsThePages():Void {
		for (api in ["webgl2", "webgl"]) for (mode in (api == "webgl" ? [0] : [0, 1])) for (padding in [0, 2]) for (premultiplied in [false, true]) {
			var rig = GlRig.open(0, api);
			if (rig == null) {
				Assert.pass();
				continue;
			}
			var said = '$api, ${mode == 1 ? "array" : "pages"}, padding $padding, premultiplied $premultiplied', options = new TextureTreeOptions(64, 64, padding, 1, null, CPU, mode == 1 ? ADVANCED : STANDARD);
			options.premultipliedAlpha = premultiplied;
			var tree = new TextureTree(null, options, rig.runtime), lot = new Lot(padding + mode * 7), kept = new Map<String, PictureFixture>(), next = 0;
			Assert.equals(mode == 1, tree.family != null);
			for (frame in 0...24) {
				// Now and then more changes than anybody would keep a list of
				for (_ in 0...(frame % 6 == 5 ? 90 : 1 + lot.below(6))) {
					var names = [for (name in kept.keys()) name];
					names.sort(Reflect.compare);
					if (names.length == 0 || names.length < 48 && lot.chance(3)) {
						var one = PictureFixture.numbered(1 + lot.below(16), 1 + lot.below(16), null, 1 + lot.below(6));
						kept.set("p" + next, one);
						tree.addPixels("p" + next++, one.width, one.height, one.pixels, premultiplied);
					} else if (lot.chance(4)) {
						var name = lot.pick(names);
						tree.evict(name);
						kept.remove(name);
					} else {
						var name = lot.pick(names), was = kept.get(name), one = PictureFixture.numbered(was.width, was.height, null, 1 + lot.below(6));
						kept.set(name, one);
						tree.updatePixels(name, one.width, one.height, one.pixels, premultiplied);
					}
				}
				var fault = shown(rig, tree, kept);
				Assert.isNull(fault, 'frame $frame, $said: $fault');
				if (fault != null) break;
				// And with nothing changed, nothing is sent
				fault = shown(rig, tree, kept);
				Assert.isNull(fault, 'frame $frame again, $said: $fault');
				if (GlRig.COUNTS) Assert.equals(0, rig.last.textureBytes, 'frame $frame, $said');
			}
			Assert.equals(0, rig.error(), said);
			var memory = rig.meter.textureMemory;
			tree.dispose();
			rig.draw(new Sprite(), 8, 8);
			if (GlRig.COUNTS) Assert.isTrue(rig.meter.textureMemory <= memory - 64 * 64 * 4, '$said: ${rig.meter.textureMemory} of $memory bytes are still there');
			rig.dispose();
		}
	}

	/** One small picture that changes costs its own size and its edge's, not its page's. */
	public function testASmallChangeSendsLittle():Void {
		for (mode in 0...2) {
			var rig = GlRig.open();
			if (rig == null) {
				Assert.pass();
				return;
			}
			var tree = new TextureTree(null, new TextureTreeOptions(128, 128, 1, 1, null, CPU, mode == 1 ? ADVANCED : STANDARD), rig.runtime), kept = new Map<String, PictureFixture>();
			for (i in 0...40) {
				kept.set("p" + i, PictureFixture.numbered(16, 16, null, i % 6 + 1));
				tree.addPixels("p" + i, 16, 16, kept["p" + i].pixels, false);
			}
			Assert.isNull(shown(rig, tree, kept));
			if (GlRig.COUNTS) Assert.isTrue(rig.last.textureBytes >= 40 * 18 * 18 * 4);
			for (i in [0, 7, 39]) {
				var one = PictureFixture.numbered(16, 16, null, 7);
				kept.set("p" + i, one);
				tree.updatePixels("p" + i, 16, 16, one.pixels, false);
				Assert.isNull(shown(rig, tree, kept));
				if (GlRig.COUNTS) Assert.equals(18 * 18 * 4, rig.last.textureBytes);
			}
			tree.dispose();
			rig.dispose();
		}
	}

	/** Every picture in a square of its own. **/
	static function shown(rig:GlRig, tree:TextureTree, kept:Map<String, PictureFixture>):Null<String> {
		var root = new Sprite(), names = [for (name in kept.keys()) name], should = new PictureFixture(CELL * ACROSS, CELL * ACROSS);
		names.sort(Reflect.compare);
		for (i in 0...should.width * should.height) should.pixels.setInt32(i * 4, 0xFF000000);
		for (i => name in names) {
			var image = new Image(tree.getTexture(name));
			image.x = i % ACROSS * CELL;
			image.y = Std.int(i / ACROSS) * CELL;
			root.addChild(image);
			should.paste(kept.get(name), Std.int(image.x), Std.int(image.y));
		}
		var seen = rig.draw(root, should.width, should.height);
		root.dispose();
		return PageAudit.unlike(seen, PageAudit.argb(should));
	}
}
