package cases.rendering;

import gx.display.Image;
import gx.display.Sprite;
import gx.errors.ArgumentError;
import gx.math.Rectangle;
import gx.textures.Bc7Encoder;
import gx.textures.Texture;
import gx.textures.TextureArrayFamily;
import gx.textures.TextureArrayPreparationStep;
import gx.textures.TextureOptions;
import gx.textures.TextureSmoothing;
import haxe.io.Bytes;
import support.GlRig;
import support.HandDrawn;
import support.Lot;
import support.PageAudit;
import support.PictureFixture;
import utest.Assert;
import utest.Test;

/** Whatever way a texture gets to the graphics card, in one go or in steps, by itself or in an array, what is drawn is what it holds. */
@:access(gx.textures.TextureData)
class TextureUploadsWebGlTest extends Test {
	#if vulkan
	// It sends textures in steps, which only the OpenGL renderer has
	public function testNothing():Void Assert.pass();
	#else
	static inline final WIDTH = 16;
	static inline final HEIGHT = 8;

	var rig:Null<GlRig>;

	function open(api:String = "webgl2"):Bool {
		rig = GlRig.open(0, api);
		if (rig == null) Assert.pass();
		// The white pixel plain colors are drawn with is sent now, and not counted later
		if (rig != null) rig.context.prepareTextureUploads();
		return rig != null;
	}

	/** Drawn at half its size, each pixel is what four were, whatever changed since the smaller copies were first made. */
	public function testSmallerCopiesFollowEveryChange():Void {
		for (way in [{api: "webgl2", array: false}, {api: "webgl2", array: true}, {api: "webgl", array: false}]) {
			if (!open(way.api)) continue;
			var pictures = [for (i in 0...3) picture(i)], textures = [for (one in pictures) texture(one, true)], family = new TextureArrayFamily("small");
			if (way.array) for (one in textures) family.addTexture(one);
			for (step in 0...5) {
				if (step > 0) {
					var which = step % 3, part = PictureFixture.numbered(6, 4, null, 40 + step), x = step * 2, y = step % 4;
					if (step == 4) {
						pictures[which] = picture(60);
						textures[which].data.__replacePixels(WIDTH, HEIGHT, pictures[which].pixels.sub(0, WIDTH * HEIGHT * 4), false);
					} else {
						pictures[which].paste(part, x, y);
						textures[which].data.__updatePixelRegion(x, y, 6, 4, part.pixels);
					}
				}
				var scene = new Sprite(), should = new PictureFixture(WIDTH >> 1, HEIGHT * 3 >> 1);
				for (i => one in textures) {
					var image = new Image(one);
					image.textureSmoothing = TextureSmoothing.TRILINEAR;
					image.scaleX = image.scaleY = 0.5;
					image.y = i * HEIGHT >> 1;
					scene.addChild(image);
					for (y in 0...HEIGHT >> 1) for (x in 0...WIDTH >> 1) should.set(x, y + Std.int(image.y), average(pictures[i], x * 2, y * 2));
				}
				var wrong = PageAudit.unlike(rig.draw(scene, should.width, should.height), PageAudit.argb(should), 3);
				Assert.isNull(wrong, 'step $step, $way: $wrong');
				scene.dispose();
			}
			finish(textures, [family]);
		}
	}

	/** How it was drawn before doesn't matter to how it is drawn now. */
	public function testSharpSmoothAndRepeatedInTurn():Void {
		for (api in ["webgl2", "webgl"]) {
			if (!open(api)) continue;
			var lot = new Lot(3), one = texture(picture(5)), seen = new Map<String, PictureFixture>();
			for (_ in 0...30) {
				var smooth = lot.pick([TextureSmoothing.NONE, TextureSmoothing.BILINEAR]), repeat = lot.chance(2), key = '$smooth $repeat';
				if (!seen.exists(key)) {
					// By a texture nobody drew before
					var fresh = texture(picture(5));
					seen.set(key, drawnThreeTimesOver(fresh, smooth, repeat));
					fresh.dispose();
				}
				var wrong = PageAudit.unlike(drawnThreeTimesOver(one, smooth, repeat), seen[key], 0);
				Assert.isNull(wrong, '$key, $api: $wrong');
			}
			var kinds = [for (key in seen.keys()) key];
			Assert.equals(4, kinds.length);
			for (a in kinds) for (b in kinds) if (a != b) Assert.notNull(PageAudit.unlike(seen[a], seen[b], 3), '$a looks like $b');
			// And one of them against what it should be
			var hand = new HandDrawn(48, 24, 0), art = PageAudit.argb(picture(5));
			hand.rect(0, 0, 48, 24, (x, y) -> art.get(x % WIDTH, y % HEIGHT), 0xFFFFFF, 1, NORMAL);
			Assert.isNull(PageAudit.unlike(seen['${TextureSmoothing.NONE} true'], hand.picture, 1));
			finish([one]);
		}
	}

	/** A texture made ready a few rows at a time takes no more than it is given each time, and isn't drawn half done. */
	public function testMadeReadyInSteps():Void {
		if (!open()) return;
		for (budget in [WIDTH * 4, WIDTH * 4 * 3 + 5, 100000]) {
			var art = picture(7), one = texture(art), steps = 0;
			rig.meter.reset();
			Assert.isFalse(rig.context.prepareTextureData(one.data, WIDTH * 4 - 1).complete, "less than a row is nothing");
			if (GlRig.COUNTS) Assert.equals(0, rig.meter.textureBytes);
			var step = inSteps(() -> rig.context.prepareTextureData(one.data, budget), budget, () -> if (steps++ > 0) Assert.raises(() -> rig.context.prepareTexture(one)));
			Assert.equals(art.pixels.length, step);
			if (GlRig.COUNTS) Assert.equals(art.pixels.length, rig.meter.textureBytes);
			rig.meter.reset();
			Assert.isTrue(rig.context.prepareTextureData(one.data, budget).complete);
			shows([one], [art], 'budget $budget');
			if (GlRig.COUNTS) Assert.equals(0, rig.last.textureBytes);

			// Changed: it is done again. Changed halfway: it says so, and can be begun again
			art = picture(8);
			one.data.__replacePixels(WIDTH, HEIGHT, art.pixels.sub(0, art.pixels.length), false);
			Assert.isFalse(rig.context.prepareTextureData(one.data, WIDTH * 4).complete);
			Assert.isFalse(rig.context.prepareTextureData(one.data, WIDTH * 4).complete);
			art = picture(9);
			one.data.__replacePixels(WIDTH, HEIGHT, art.pixels.sub(0, art.pixels.length), false);
			Assert.raises(() -> rig.context.prepareTextureData(one.data, WIDTH * 4));
			inSteps(() -> rig.context.prepareTextureData(one.data, budget), budget);
			shows([one], [art], 'again, budget $budget');

			// Given up, it is as if it had never been begun
			var other = texture(art), before = rig.meter.textureMemory;
			rig.context.prepareTextureData(other.data, budget);
			if (GlRig.COUNTS) Assert.isTrue(rig.meter.textureMemory > before);
			rig.context.cancelTexturePreparation(other.data);
			if (GlRig.COUNTS) Assert.equals(before, rig.meter.textureMemory);
			shows([other], [art], 'after giving up, budget $budget');
			one.dispose();
			other.dispose();
		}
		finish([]);
	}

	public function testAnArrayMadeReadyInSteps():Void {
		if (!open()) return;
		for (budget in [WIDTH * 4, WIDTH * 4 * 11 + 3, 100000]) {
			var arts = [for (i in 0...3) picture(10 + i)], textures = [for (one in arts) texture(one)], family = new TextureArrayFamily("steps");
			for (one in textures) family.addTexture(one);
			rig.meter.reset();
			Assert.isFalse(rig.context.prepareTextureArray(family, WIDTH * 4 - 1).complete);
			Assert.equals(WIDTH * HEIGHT * 4 * 3, inSteps(() -> rig.context.prepareTextureArray(family, budget), budget));
			if (GlRig.COUNTS) Assert.equals(WIDTH * HEIGHT * 4 * 3, rig.meter.textureBytes);
			shows(textures, arts, 'array, budget $budget');
			Assert.equals(1, rig.last.draws);
			if (GlRig.COUNTS) Assert.equals(0, rig.last.textureBytes);

			// One layer changes: until all of it is there, the others are drawn as they were
			var part = PictureFixture.numbered(5, 6, null, 77);
			arts[1].paste(part, 3, 2);
			textures[1].data.__updatePixelRegion(3, 2, 5, 6, part.pixels);
			rig.meter.reset();
			Assert.isFalse(rig.context.refreshTextureArrayLayer(textures[1].data, 5 * 4).complete);
			shows([textures[0], textures[2]], [arts[0], arts[2]], "while another layer is under way");
			inSteps(() -> rig.context.refreshTextureArrayLayer(textures[1].data, budget), budget);
			shows(textures, arts, 'a layer, budget $budget');
			if (GlRig.COUNTS) Assert.equals(0, rig.last.textureBytes);

			// Given up, the whole change is sent with the next frame
			arts[2].paste(part, 1, 1);
			textures[2].data.__updatePixelRegion(1, 1, 5, 6, part.pixels);
			rig.context.refreshTextureArrayLayer(textures[2].data, 5 * 4);
			rig.context.cancelTextureArrayLayerRefresh(textures[2].data);
			shows(textures, arts, 'given up, budget $budget');

			var before = rig.meter.textureMemory;
			rig.context.cancelTextureArrayPreparation(family);
			if (GlRig.COUNTS) Assert.isTrue(rig.meter.textureMemory <= before - WIDTH * HEIGHT * 4 * 3);
			shows(textures, arts, 'sent whole, budget $budget');
			for (one in textures) one.dispose();
			family.dispose();
		}
		finish([]);
	}

	/** An array that is ready takes nothing more, and one of which something changed is made ready anew, halfway through as well. */
	public function testAnArrayAskedForAgain():Void {
		if (!open()) return;
		var row = WIDTH * 4, whole = row * HEIGHT, arts = [for (i in 0...3) picture(30 + i)], textures = [for (one in arts) texture(one)], family = new TextureArrayFamily("again"), lonely = texture(picture(40));
		// The second place stays empty
		for (i in 0...3) family.addTextureData(textures[i].data, i == 0 ? 0 : i + 1);
		var ready = () -> inSteps(() -> rig.context.prepareTextureArray(family, whole), whole);
		for (layer in [-1, 1, 4]) Assert.raises(() -> rig.context.prepareTextureArrayBinding(family, layer), ArgumentError);
		Assert.raises(() -> rig.context.prepareTextureArrayBinding(null, 0), ArgumentError);
		Assert.raises(() -> rig.context.prepareTextureArray(family, -1), ArgumentError);
		Assert.raises(() -> rig.context.prepareTextureArray(family, whole, Math.NaN), ArgumentError);
		// Nothing is there yet to be refreshed, and one in no array never has anything
		for (one in [textures[0], lonely]) Assert.raises(() -> rig.context.refreshTextureArrayLayer(one.data, whole));
		Assert.isFalse(rig.context.prepareTextureArray(family, whole, 0).complete, "its time was over before it began");
		Assert.equals(whole * 3, ready());
		for (layer in [0, 2, 3]) Assert.notNull(rig.context.prepareTextureArrayBinding(family, layer));
		Assert.raises(() -> rig.context.refreshTextureArrayLayer(textures[0].data, -1), ArgumentError);
		rig.meter.reset();
		Assert.isTrue(rig.context.prepareTextureArray(family, 0).complete);
		for (one in textures) Assert.isTrue(rig.context.refreshTextureArrayLayer(one.data, 0).complete);
		shows(textures, arts, "ready");
		if (GlRig.COUNTS) Assert.equals(0, rig.meter.textureBytes);
		for (i in 0...3) {
			var part = PictureFixture.numbered(4, 3, null, 50 + i);
			arts[i].paste(part, 2 * i, i);
			textures[i].data.__updatePixelRegion(2 * i, i, 4, 3, part.pixels);
			// By itself only what changed is sent, and the array is ready with that
			if (i == 1) Assert.equals(4 * 3 * 4, inSteps(() -> rig.context.refreshTextureArrayLayer(textures[i].data, 16), 16));
			Assert.equals(i == 1 ? 0 : whole * 3, ready(), 'layer $i');
			shows(textures, arts, 'layer $i changed');
			if (GlRig.COUNTS) Assert.equals(0, rig.last.textureBytes);
		}
		// Halfway through, one changes: all of it is sent again, and nothing of what it was is left
		rig.context.cancelTextureArrayPreparation(family);
		for (_ in 0...3) Assert.isFalse(rig.context.prepareTextureArray(family, row).complete);
		arts[2] = picture(44);
		textures[2].data.__replacePixels(WIDTH, HEIGHT, arts[2].pixels.sub(0, whole), false);
		Assert.equals(whole * 3, ready());
		shows(textures, arts, "begun again");
		// One more in the array
		family.addTexture(lonely);
		Assert.equals(1, lonely.data.arrayFamilyLayer);
		Assert.equals(whole * 4, ready());
		shows(textures.concat([lonely]), arts.concat([picture(40)]), "one more");
		Assert.equals(1, rig.last.draws);
		finish(textures.concat([lonely]), [family]);
	}

	/** Pictures in blocks look the same by themselves, in an array, and in an array made ready in steps. */
	public function testBlocks():Void {
		if (!open()) return;
		var arts = [for (i in 0...3) smoothPicture(i)], blocks = [for (art in arts) Bc7Encoder.encodeDds(art.pixels, WIDTH, HEIGHT)], options = new TextureOptions(1, false, false);
		var make = () -> [for (one in blocks) Texture.fromCompressedBytes(one, "art.dds", options)], alone = make();
		rig.context.prepareTextureUploads();
		if (!rig.context.supportsPackedTextureFamily(alone[0].data.compressed.family)) {
			trace("No BC7 here: blocks weren't looked at.");
			finish(alone);
			return;
		}
		shows(alone, arts, "by themselves", 10);
		if (GlRig.COUNTS) Assert.equals(3 * WIDTH * HEIGHT, rig.last.textureBytes);
		for (steps in [false, true]) {
			var textures = make(), family = new TextureArrayFamily("blocks");
			for (one in textures) family.addTexture(one);
			if (steps) inSteps(() -> rig.context.prepareTextureArray(family, WIDTH * 4), WIDTH * 4);
			shows(textures, arts, 'in an array', 10);
			Assert.equals(1, rig.last.draws);
			for (one in textures) one.dispose();
			family.dispose();
		}
		finish(alone);
	}

	/** What the card has comes back as it was sent, and what is drawn onto a texture there is drawn from then on, in an array too. */
	public function testReadBackAndDrawnOnto():Void {
		for (way in [{api: "webgl2", array: false}, {api: "webgl2", array: true}, {api: "webgl", array: false}]) {
			if (!open(way.api)) continue;
			var arts = [picture(20), picture(21)], textures = [for (art in arts) texture(art)], family = new TextureArrayFamily("onto"), small = PictureFixture.numbered(5, 3, null, 30);
			var stamp = small.texture();
			shows(textures, arts, 'before, ${way.api}, array ${way.array}');
			same(textures[1], arts[1], 'before, ${way.api}, array ${way.array}');
			rig.context.drawTextureToTexture(textures[1], stamp, 4, 2);
			arts[1].paste(small, 4, 2);
			same(textures[1], arts[1], '${way.api}, array ${way.array}');
			if (way.array) for (one in textures) family.addTexture(one);
			shows(textures, arts, 'drawn onto, ${way.api}, array ${way.array}');
			rig.context.drawTextureToTexture(textures[1], stamp, 0, 5);
			arts[1].paste(small, 0, 5);
			shows(textures, arts, 'drawn onto again, ${way.api}, array ${way.array}');
			same(textures[1], arts[1], 'again, ${way.api}, array ${way.array}');
			same(textures[0], arts[0], 'the other, ${way.api}, array ${way.array}');
			stamp.dispose();
			finish(textures, [family]);
		}
	}

	/** The bytes told are the bytes there are, whatever comes, changes size, joins an array and goes. */
	public function testMemoryIsWhatItSays():Void {
		if (!open()) return;
		var lot = new Lot(12), alive = new Array<{texture:Texture, art:PictureFixture}>(), family = new TextureArrayFamily("memory"), highest = 0.0;
		for (step in 0...120) {
			switch (lot.below(4)) {
				case 0 | 1:
					var inArray = lot.chance(2) && family.layerCount < 6, art = inArray ? picture(step % 200) : PictureFixture.numbered(1 + lot.below(16), 1 + lot.below(8), null, 1 + step % 6), made = art.texture();
					if (inArray) family.addTexture(made);
					alive.push({texture: made, art: art});
				case 2 if (alive.length > 0):
					var one = lot.pick(alive);
					if (one.texture.data.arrayFamily != null) family.removeTexture(one.texture);
					one.texture.dispose();
					alive.remove(one);
				case 3 if (alive.length > 0):
					var one = lot.pick(alive);
					if (one.texture.data.arrayFamily == null) {
						one.art = PictureFixture.numbered(1 + lot.below(16), 1 + lot.below(8), null, 9);
						one.texture.dispose();
						one.texture = one.art.texture();
					}
				default:
			}
			var shown = alive.slice(0, 8);
			shows([for (one in shown) one.texture], [for (one in shown) one.art], 'step $step');
			var told = rig.context.getTextureMemoryStats(), sum = 0.0;
			if (GlRig.COUNTS) Assert.equals(rig.meter.textureMemory, Std.int(told.texture2DBytes + told.textureArrayBytes), 'step $step');
			Assert.floatEquals(told.totalBytes, told.texture2DBytes + told.textureArrayBytes + told.renderTargetBytes);
			Assert.floatEquals(told.totalBytes, told.allocatedBytes - told.releasedBytes);
			if (told.totalBytes > highest) highest = told.totalBytes;
			Assert.isTrue(told.peakBytes >= highest);
			for (one in shown) if (one.texture.data.arrayFamily == null) Assert.floatEquals(one.art.width * one.art.height * 4, rig.context.getTextureDataMemoryBytes(one.texture.data));
		}
		for (one in alive) one.texture.dispose();
		finish([], [family]);
	}

	/** Runs `step` until it is done and gives back what it sent in all: never more at once than `budget`. **/
	function inSteps(step:Void->TextureArrayPreparationStep, budget:Int, ?between:Void->Void):Int {
		var all = 0, count = 0;
		while (true) {
			var before = rig.meter.textureBytes, done = step(), now = GlRig.COUNTS ? rig.meter.textureBytes - before : done.uploadedBytes;
			all += now;
			Assert.isTrue(now <= budget, '$now bytes of $budget');
			if (done.complete || count++ > 200) break;
			if (between != null) between();
		}
		Assert.isTrue(count < 200, "it never ends");
		return all;
	}

	/** Draws `textures` one under another and compares them with `arts`. **/
	function shows(textures:Array<Texture>, arts:Array<PictureFixture>, said:String, slack:Int = 1):Void {
		var scene = new Sprite(), hand = new HandDrawn(WIDTH, HEIGHT * 8, 0);
		for (i => texture in textures) {
			var image = new Image(texture), art = PageAudit.argb(arts[i]);
			image.y = i * HEIGHT;
			image.textureSmoothing = TextureSmoothing.NONE;
			scene.addChild(image);
			hand.rect(0, i * HEIGHT, art.width, art.height, art.get, 0xFFFFFF, 1, NORMAL);
		}
		var wrong = PageAudit.unlike(rig.draw(scene, WIDTH, HEIGHT * 8), hand.picture, slack);
		Assert.isNull(wrong, '$said: $wrong');
		scene.dispose();
	}

	/** Reads `texture` back from the card. **/
	function same(texture:Texture, art:PictureFixture, said:String):Void {
		var bitmap = rig.context.captureTextureData(texture.data), back = new PictureFixture(art.width, art.height);
		for (y in 0...art.height) for (x in 0...art.width) back.set(x, y, bitmap.getPixel32(x, y));
		bitmap.dispose();
		var wrong = PageAudit.unlike(back, PageAudit.argb(art), 1);
		Assert.isNull(wrong, 'read back, $said: $wrong');
	}

	function drawnThreeTimesOver(texture:Texture, smooth:TextureSmoothing, repeat:Bool):PictureFixture {
		var scene = new Sprite(), image = new Image(texture);
		image.textureSmoothing = smooth;
		image.textureRepeat = repeat;
		image.scaleX = image.scaleY = 3;
		// A little off, so that smooth and sharp differ
		var off = smooth == TextureSmoothing.NONE ? 0 : 0.02;
		for (corner in 0...4) image.vertexData.setTexCoords(corner, (corner == 1 || corner == 2 ? 3 : 0) + off, (corner >> 1) * 3 + off);
		image.setVertexDataChanged();
		scene.addChild(image);
		var seen = rig.draw(scene, 48, 24);
		scene.dispose();
		return seen;
	}

	function finish(textures:Array<Texture>, ?families:Array<TextureArrayFamily>):Void {
		for (one in textures) one.dispose();
		if (families != null) for (one in families) one.dispose();
		rig.draw(new Sprite(), 8, 8);
		// The white pixel plain colors are drawn with may stay
		if (GlRig.COUNTS) Assert.isTrue(rig.meter.textureMemory <= 4, '${rig.meter.textureMemory} bytes are still there');
		Assert.equals(0, rig.error());
		rig.dispose();
	}

	static function picture(seed:Int):PictureFixture return PictureFixture.numbered(WIDTH, HEIGHT, null, seed);

	/** Blocks hold little by little better than all at once. **/
	static function smoothPicture(seed:Int):PictureFixture {
		var made = new PictureFixture(WIDTH, HEIGHT);
		for (y in 0...HEIGHT) for (x in 0...WIDTH) made.set(x, y, 0xFF000000 | ((x * 10 + 40) << 16) | ((x * 10 + 20 * seed) << 8) | (seed * 90 + 20));
		return made;
	}

	static function texture(art:PictureFixture, small:Bool = false):Texture
		return Texture.fromPixels(art.width, art.height, art.pixels.sub(0, art.pixels.length), new TextureOptions(1, small, false));

	static function average(art:PictureFixture, x:Int, y:Int):Int {
		var made = 0;
		for (shift in [0, 8, 16, 24]) {
			var sum = 0;
			for (dy in 0...2) for (dx in 0...2) sum += (art.get(x + dx, y + dy) >>> shift) & 255;
			made |= (sum >> 2) << shift;
		}
		return made;
	}
	#end
}
