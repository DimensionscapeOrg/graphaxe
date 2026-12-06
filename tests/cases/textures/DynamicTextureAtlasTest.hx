package cases.textures;

import gx.assets.PackedTextureVariantFamily;
import gx.display.BitmapData;
import gx.display.Image;
import gx.display.Sprite;
import gx.errors.ArgumentError;
import gx.errors.StateError;
import gx.math.Matrix;
import gx.math.Rectangle;
import gx.textures.CompressedTextureData;
import gx.textures.DynamicTextureAtlas;
import gx.textures.DynamicTextureAtlasOptions;
import gx.textures.RenderTexture;
import gx.textures.Texture;
import gx.textures.TextureArrayFamily;
import gx.textures.TextureData;
import gx.textures.TextureOptions;
import gx.textures.TextureSmoothing;
import haxe.io.Bytes;
import support.GlRig;
import support.Lot;
import support.PageAudit;
import support.PictureFixture;
import utest.Assert;
import utest.Test;

/** One page that pictures are packed on by itself, without a tree. */
class DynamicTextureAtlasTest extends Test {
	var made:Array<Texture>;

	function setup():Void made = [];

	function teardown():Void for (texture in made) texture.dispose();

	/** A page of another scale takes its measures in units, and its room is in pixels. */
	public function testEvictingFromAScaledPage():Void {
		var atlas = new DynamicTextureAtlas(null, new DynamicTextureAtlasOptions(32, 32, 1, 2));
		for (name in ["a", "b"]) atlas.addPixels(name, 12, 28, PictureFixture.numbered(12, 28).pixels, false);
		Assert.isFalse(atlas.canFit(12, 28));
		Assert.isTrue(atlas.evict("a"));
		Assert.isTrue(atlas.canFit(12, 28));
		atlas.dispose();
	}

	/** By lot, against a plain list of what should be there, at every padding and at scales where a pixel isn't a unit. */
	public function testPicturesComeAndGo():Void {
		var full = 0;
		for (padding in 0...3) for (scale in [1.0, 2.0]) {
			var lot = new Lot(padding * 7 + Std.int(scale)), atlas = page(64, 48, padding, scale), kept = new Map<String, PictureFixture>();
			for (step in 0...160) {
				var names = [for (name in kept.keys()) name], said = 'step $step, padding $padding, scale $scale';
				names.sort(Reflect.compare);
				if (names.length > 0 && lot.chance(3)) {
					var name = lot.pick(names);
					Assert.isTrue(atlas.evict(name, lot.chance(2)), said);
					Assert.isFalse(atlas.evict(name), said);
					kept.remove(name);
				} else {
					var one = PictureFixture.numbered(1 + lot.below(14), 1 + lot.below(14), null, 1 + lot.below(6)), name = "p" + step;
					if (atlas.canFit(one.width, one.height)) {
						switch (lot.below(3)) {
							case 0: atlas.addPixels(name, one.width, one.height, one.pixels, false);
							case 1: atlas.addTexture(name, texture(one, scale));
							default: atlas.addBitmapData(name, texture(one, scale).toBitmapData());
						}
						kept.set(name, one);
					} else {
						full++;
						Assert.raises(() -> atlas.addPixels(name, one.width, one.height, one.pixels, false), ArgumentError);
						Assert.isNull(atlas.getTexture(name));
					}
				}
				ok(audit(atlas, kept, padding), said);
			}
			atlas.dispose();
		}
		Assert.isTrue(full > 20, 'Full only $full times');
	}

	/** Compacting closes the gaps, so there is room again, and every name has what it had: crop, turn and mirroring too. */
	public function testCompactingKeepsHowAPictureIsDrawn():Void {
		var atlas = page(64, 64, 1), sheet = PictureFixture.numbered(20, 20), source = texture(sheet), kept = new Map<String, PictureFixture>();
		atlas.addTexture("first", texture(PictureFixture.numbered(11, 9, null, 2)));
		atlas.addTexture("framed", Texture.fromTexture(source, new Rectangle(1, 2, 8, 5), new Rectangle(-3, -4, 16, 12)));
		atlas.addTexture("turned", Texture.fromTexture(source, new Rectangle(9, 0, 6, 9), null, true));
		atlas.addTexture("across", Texture.fromTexture(source, new Rectangle(0, 9, 7, 6), null, false, true));
		atlas.addTexture("down", Texture.fromTexture(source, new Rectangle(7, 10, 9, 8), null, false, false, true));
		// The same pixels under another name are there once
		atlas.addTexture("across too", Texture.fromTexture(source, new Rectangle(0, 9, 7, 6)));
		kept.set("framed", sheet.cut(1, 2, 8, 5));
		kept.set("turned", sheet.cut(9, 0, 6, 9));
		kept.set("across", sheet.cut(0, 9, 7, 6));
		kept.set("across too", kept["across"]);
		kept.set("down", sheet.cut(7, 10, 9, 8));
		for (round in 0...2) {
			if (round == 1) {
				atlas.evict("first");
				Assert.isTrue(atlas.compact());
				ok(audit(atlas, kept, 1));
			}
			Assert.isTrue(atlas.getRegion("across").equals(atlas.getRegion("across too")));
			var framed = atlas.getTexture("framed");
			Assert.isTrue(framed.frame.equals(new Rectangle(-3, -4, 16, 12)));
			Assert.equals(16.0, framed.width);
			Assert.isTrue(atlas.getTexture("turned").rotated && !framed.rotated);
			Assert.isTrue(atlas.getTexture("across").flipX && !atlas.getTexture("across").flipY && !atlas.getTexture("across too").flipX);
			Assert.isTrue(atlas.getTexture("down").flipY && !atlas.getTexture("down").flipX);
		}
		// Packed again it is still known, and isn't packed twice
		atlas.addTexture("across three", Texture.fromTexture(source, new Rectangle(0, 9, 7, 6)));
		Assert.isTrue(atlas.getRegion("across").equals(atlas.getRegion("across three")));
		// One name of three goes and the pixels stay, and with the last their room does
		for (name in ["across", "across three"]) atlas.evict(name);
		kept.remove("across");
		ok(audit(atlas, kept, 1));
		atlas.evict("across too");
		kept.remove("across too");
		ok(audit(atlas, kept, 1));
		atlas.addTexture("across", Texture.fromTexture(source, new Rectangle(0, 9, 7, 6)));
		kept.set("across", sheet.cut(0, 9, 7, 6));
		ok(audit(atlas, kept, 1));
		atlas.dispose();
	}

	public function testCompactingMakesRoom():Void {
		var atlas = page(40, 40, 0), kept = new Map<String, PictureFixture>();
		for (i in 0...16) {
			var one = PictureFixture.numbered(10, 10, null, i % 6 + 1);
			kept.set("p" + i, one);
			atlas.addPixels("p" + i, 10, 10, one.pixels, false);
		}
		Assert.isFalse(atlas.canFit(1, 1));
		for (i in 0...16) if ((i + Std.int(i / 4)) % 2 == 0) {
			atlas.evict("p" + i);
			kept.remove("p" + i);
		}
		// Half of it is free, in squares that touch only at their corners
		Assert.isTrue(atlas.canFit(10, 10));
		Assert.isFalse(atlas.canFit(20, 10) || atlas.canFit(10, 20) || atlas.canFit(11, 11));
		Assert.isTrue(atlas.compact());
		Assert.isTrue(atlas.canFit(40, 20));
		ok(audit(atlas, kept, 0));
		kept.set("wide", PictureFixture.numbered(40, 20));
		atlas.addPixels("wide", 40, 20, kept["wide"].pixels, false);
		ok(audit(atlas, kept, 0));
		atlas.dispose();
	}

	/** Free room beside free room is one, whichever of the neighbors goes last. */
	public function testNeighborsRoomIsJoined():Void {
		for (order in [[0, 1, 2, 3], [3, 2, 1, 0], [1, 0, 3, 2], [2, 3, 0, 1], [0, 2, 1, 3], [3, 1, 2, 0]]) {
			var atlas = page(20, 21, 0);
			// Something that stays, so that the page isn't simply begun again
			for (i in 0...4) atlas.addPixels("p" + i, 10, 10, PictureFixture.numbered(10, 10).pixels, false);
			atlas.addPixels("stays", 20, 1, PictureFixture.numbered(20, 1).pixels, false);
			for (i in order) atlas.evict("p" + i);
			Assert.isTrue(atlas.canFit(20, 20), 'in the order $order');
			Assert.isFalse(atlas.canFit(20, 21) || atlas.canFit(21, 20));
			atlas.dispose();
		}
	}

	public function testWhatFits():Void {
		var atlas = page(32, 24, 2);
		Assert.isTrue(atlas.canFit(28, 20) && atlas.canFit(1, 1));
		Assert.isFalse(atlas.canFit(29, 20) || atlas.canFit(28, 21) || atlas.canFit(0, 1) || atlas.canFit(1, 0) || atlas.canFit(-1, 4));
		atlas.addPixels("a", 28, 20, PictureFixture.numbered(28, 20).pixels, false);
		Assert.isFalse(atlas.canFit(1, 1));
		atlas.evict("a");
		Assert.isTrue(atlas.canFit(28, 20));
		atlas.dispose();
	}

	/** A part of a picture can be replaced: just that part, and the repeated edge when it is at one. */
	public function testAPartIsReplaced():Void {
		for (padding in 0...3) for (at in [new Rectangle(0, 0, 3, 2), new Rectangle(3, 3, 2, 4), new Rectangle(7, 6, 3, 4), new Rectangle(0, 4, 1, 1), new Rectangle(4, 0, 2, 1),
			new Rectangle(9, 3, 1, 2), new Rectangle(3, 9, 4, 1), new Rectangle(0, 0, 10, 10)]) {
			var atlas = page(48, 48, padding), before = PictureFixture.numbered(10, 10), after = PictureFixture.numbered(10, 10, null, 4), kept = new Map<String, PictureFixture>();
			for (name in ["left", "a", "right"]) {
				kept.set(name, PictureFixture.numbered(10, 10, null, name.length));
				atlas.addPixels(name, 10, 10, kept[name].pixels, false);
			}
			var data = atlas.texture.data, changed = kept["a"].cut(0, 0, 10, 10), revision = data.contentRevision;
			// What is given is the whole picture as it now is
			changed.paste(after.cut(Std.int(at.x), Std.int(at.y), Std.int(at.width), Std.int(at.height)), Std.int(at.x), Std.int(at.y));
			var bitmap = texture(changed).toBitmapData(), view = atlas.updateBitmapDataRegion("a", bitmap, at);
			Assert.isTrue(view.region.equals(atlas.getRegion("a")));
			Assert.equals(data, atlas.texture.data);
			Assert.isTrue(data.contentRevision > revision);
			kept.set("a", changed);
			ok(audit(atlas, kept, padding), 'part $at, padding $padding');
			atlas.dispose();
		}
	}

	public function testPartsThatCannotBeReplaced():Void {
		var atlas = page(48, 48, 1), one = PictureFixture.numbered(10, 8), bitmap = texture(one).toBitmapData();
		atlas.addPixels("a", 10, 8, one.pixels, false);
		for (at in [null, new Rectangle(0.5, 0, 2, 2), new Rectangle(0, 0.5, 2, 2), new Rectangle(0, 0, 1.5, 2), new Rectangle(0, 0, 2, 1.5), new Rectangle(-1, 0, 2, 2),
			new Rectangle(0, -1, 2, 2), new Rectangle(0, 0, 0, 2), new Rectangle(0, 0, 2, 0), new Rectangle(9, 0, 2, 2), new Rectangle(0, 7, 2, 2)])
			Assert.raises(() -> atlas.updateBitmapDataRegion("a", bitmap, at), ArgumentError, '$at');
		var narrow = new BitmapData(9, 8, true, 0), low = new BitmapData(10, 7, true, 0);
		Assert.raises(() -> atlas.updateBitmapData("a", narrow), ArgumentError);
		Assert.raises(() -> atlas.updateBitmapData("a", low), ArgumentError);
		Assert.raises(() -> atlas.updateBitmapData("a", null), ArgumentError);
		Assert.raises(() -> atlas.updateBitmapData("none", bitmap), ArgumentError);
		// Nor of one that is drawn in another way than it is stored
		var source = texture(one);
		atlas.addTexture("turned", Texture.fromTexture(source, null, null, true));
		atlas.addTexture("across", Texture.fromTexture(texture(one), null, null, false, true));
		atlas.addTexture("down", Texture.fromTexture(texture(one), null, null, false, false, true));
		atlas.addTexture("framed", Texture.fromTexture(texture(one), null, new Rectangle(-1, -1, 12, 12)));
		for (name in ["turned", "across", "down", "framed"]) Assert.raises(() -> atlas.updateBitmapData(name, bitmap), ArgumentError, name);
		ok(audit(atlas, ["a" => one, "turned" => one, "across" => one, "down" => one, "framed" => one], 1, 5));
		atlas.dispose();
	}

	/** What was packed from a texture that has changed since isn't taken for the texture as it is now. */
	public function testAChangedSourceIsPackedAgain():Void {
		var atlas = page(48, 48, 1), sheet = page(16, 16, 0), one = PictureFixture.numbered(8, 8), two = PictureFixture.numbered(8, 8, null, 3);
		sheet.addPixels("x", 8, 8, one.pixels, false);
		atlas.addTexture("a", sheet.getTexture("x"));
		atlas.addTexture("a again", sheet.getTexture("x"));
		sheet.updatePixels("x", 8, 8, two.pixels, false);
		atlas.addTexture("b", sheet.getTexture("x"));
		Assert.isTrue(atlas.getRegion("a").equals(atlas.getRegion("a again")));
		ok(audit(atlas, ["a" => one, "a again" => one, "b" => two], 1));
		// Other parts of one texture aren't each other
		var big = texture(PictureFixture.numbered(16, 16, null, 5));
		for (i => at in [new Rectangle(0, 0, 4, 4), new Rectangle(1, 0, 4, 4), new Rectangle(0, 1, 4, 4), new Rectangle(0, 0, 5, 4), new Rectangle(0, 0, 4, 5)])
			atlas.addTexture("part" + i, Texture.fromTexture(big, at));
		var whole = PictureFixture.numbered(16, 16, null, 5);
		ok(audit(atlas, [
			"a" => one, "a again" => one, "b" => two, "part0" => whole.cut(0, 0, 4, 4), "part1" => whole.cut(1, 0, 4, 4), "part2" => whole.cut(0, 1, 4, 4),
			"part3" => whole.cut(0, 0, 5, 4), "part4" => whole.cut(0, 0, 4, 5)
		], 1));
		sheet.dispose();
		atlas.dispose();
	}

	public function testClearingAndLettingGo():Void {
		var atlas = page(32, 32, 1), one = PictureFixture.numbered(8, 8);
		Assert.isFalse(atlas.compact());
		atlas.addPixels("a", 8, 8, one.pixels, false);
		atlas.clear();
		Assert.same([], atlas.getNames());
		Assert.isNull(atlas.getTexture("a"));
		Assert.isTrue(atlas.canFit(30, 30));
		// The room of what was there holds nothing of it
		atlas.addPixels("b", 4, 4, one.cut(0, 0, 4, 4).pixels, false);
		ok(audit(atlas, ["b" => one.cut(0, 0, 4, 4)], 1));
		var left = 0;
		for (i in 0...32 * 32) if (atlas.texture.data.pixels.getInt32(i * 4) != 0) left++;
		Assert.equals(36, left);
		Assert.isFalse(atlas.evict(null) || atlas.evict("a"));
		var data = atlas.texture.data;
		atlas.dispose();
		atlas.dispose();
		Assert.isTrue(data.disposed);
		Assert.isNull(atlas.texture);
		Assert.equals(-1, atlas.arrayLayer);
		Assert.isNull(atlas.getTexture("b"));
		var bitmap = new BitmapData(4, 4, true, 0), calls:Array<Void->Void> = [
			() -> atlas.addPixels("c", 4, 4, one.cut(0, 0, 4, 4).pixels, false), () -> atlas.beginPixels("c", 4, 4, one.cut(0, 0, 4, 4).pixels, false),
			() -> atlas.addBitmapData("c", bitmap), () -> atlas.addTexture("c", texture(one)), () -> atlas.updateBitmapData("b", bitmap),
			() -> atlas.updatePixels("b", 4, 4, one.cut(0, 0, 4, 4).pixels, false), () -> atlas.canFit(1, 1), () -> atlas.clear(), () -> atlas.compact(), () -> atlas.evict("b")
		];
		for (i => call in calls) Assert.raises(call, StateError, 'call $i');
	}

	/** Half written, a picture's rows are where they will be, and letting go of the page meanwhile stops the writing. */
	public function testAPictureWrittenBitByBit():Void {
		var atlas = page(32, 32, 1), one = PictureFixture.numbered(6, 5), begun = atlas.beginPixels("a", 6, 5, one.pixels, false), row = 8 * 4;
		Assert.raises(() -> begun.advance(-1), ArgumentError);
		Assert.equals(3 * row, begun.advance(3 * row + 5));
		Assert.isFalse(begun.complete);
		Assert.equals(4 * row, begun.advance(1000000));
		Assert.isTrue(begun.complete);
		ok(audit(atlas, ["a" => one], 1));
		var late = atlas.beginPixels("b", 6, 5, one.pixels, false);
		atlas.dispose();
		Assert.raises(() -> late.advance(1000), StateError);
	}

	/** A picture that goes before it is written leaves its room to others, and the page can be packed anew. */
	public function testAPictureGoesHalfWritten():Void {
		var atlas = page(32, 32, 1), one = PictureFixture.numbered(6, 5), two = PictureFixture.numbered(6, 5, null, 4), kept = ["first" => two, "last" => two];
		atlas.addPixels("first", 6, 5, two.pixels, false);
		var writing = [for (name in ["a", "b"]) atlas.beginPixels(name, 6, 5, one.pixels, false)];
		atlas.addPixels("last", 6, 5, two.pixels, false);
		for (begun in writing) begun.advance(8 * 4 * 2);
		// Not while another is being written
		atlas.evict("a");
		Assert.isFalse(atlas.compact());
		atlas.evict("b");
		ok(audit(atlas, kept, 1));
		var room = page(32, 32, 1);
		for (name in ["first", "last"]) room.addPixels(name, 6, 5, two.pixels, false);
		Assert.isTrue(atlas.compact());
		Assert.equals(room.occupancy, atlas.occupancy);
		ok(audit(atlas, kept, 1));
		room.dispose();
		atlas.dispose();
	}

	/** The page's place in an array is kept when it is begun again. */
	public function testAPageInAnArrayStaysInItsLayer():Void {
		var atlas = page(32, 32, 1), family = new TextureArrayFamily("page"), one = PictureFixture.numbered(8, 8);
		Assert.equals(-1, atlas.arrayLayer);
		Assert.equals(atlas, atlas.assignArrayFamily(family, 3));
		Assert.equals(3, atlas.arrayLayer);
		Assert.equals(atlas.texture.data, family.getTextureDataAt(3));
		atlas.addPixels("a", 8, 8, one.pixels, false);
		atlas.addPixels("b", 8, 8, one.pixels, false);
		atlas.evict("a", true);
		Assert.equals(atlas.texture.data, family.getTextureDataAt(3));
		atlas.clear();
		Assert.equals(atlas.texture.data, family.getTextureDataAt(3));
		Assert.equals(3, atlas.arrayLayer);
		atlas.dispose();
		Assert.isNull(family.getTextureDataAt(3));
		family.dispose();
	}

	/** What is refused takes neither a name nor room. */
	public function testWhatIsNotTaken():Void {
		var atlas = page(20, 10, 0), one = PictureFixture.numbered(10, 10), bitmap = texture(one).toBitmapData();
		var add:Array<String->Void> = [name -> atlas.addPixels(name, 10, 10, one.pixels, false), name -> atlas.beginPixels(name, 10, 10, one.pixels, false),
			name -> atlas.addBitmapData(name, bitmap), name -> atlas.addTexture(name, texture(one))];
		atlas.addPixels("a", 10, 10, one.pixels, false);
		for (i => way in add) for (name in [null, "", "a"]) {
			Assert.raises(() -> way(name), ArgumentError, 'way $i, $name');
			Assert.isTrue(atlas.canFit(10, 10), 'way $i, $name');
		}
		Assert.raises(() -> atlas.addTexture("b", null), ArgumentError);
		Assert.raises(() -> atlas.addBitmapData("b", null), ArgumentError);
		Assert.raises(() -> atlas.addTexture("b", texture(one, 2)), ArgumentError);
		var blocks = new CompressedTextureData(PackedTextureVariantFamily.BC7, 0x8E8C, 8, 8, [new CompressedTextureLevel(8, 8, Bytes.alloc(64))], "a.dds");
		var packed = new Texture(new TextureData(8, 8, null, false, null, new TextureOptions(1, false, false), blocks));
		made.push(packed);
		Assert.raises(() -> atlas.addTexture("b", packed), ArgumentError);
		Assert.isTrue(atlas.canFit(10, 10));
		Assert.same(["a"], atlas.getNames());
		atlas.addTexture("b", texture(one));
		ok(audit(atlas, ["a" => one, "b" => one], 0));
		atlas.dispose();
	}

	/** Compacted as a picture goes, what is left of the page is in one piece. */
	public function testGoingAndClosingUp():Void {
		for (close in [false, true]) {
			var atlas = page(20, 20, 0), kept = new Map<String, PictureFixture>();
			for (i in 0...4) {
				kept.set("p" + i, PictureFixture.numbered(10, 10, null, i + 1));
				atlas.addPixels("p" + i, 10, 10, kept["p" + i].pixels, false);
			}
			// The two that stay are across from each other
			var gone = [for (i in 1...4) if (atlas.getRegion("p" + i).x != atlas.getRegion("p0").x != (atlas.getRegion("p" + i).y != atlas.getRegion("p0").y)) "p" + i];
			Assert.equals(2, gone.length);
			atlas.evict(gone[0]);
			atlas.evict(gone[1], close);
			for (name in gone) kept.remove(name);
			Assert.equals(close, atlas.canFit(20, 10) || atlas.canFit(10, 20));
			ok(audit(atlas, kept, 0));
			atlas.dispose();
		}
	}

	/** Begun again, a page takes the layer it had, not the first that is free. */
	public function testALayerIsKeptWhenAnotherIsFree():Void {
		var family = new TextureArrayFamily("pages"), pages = [for (_ in 0...3) page(16, 16, 1)], one = PictureFixture.numbered(4, 4);
		for (i => atlas in pages) {
			atlas.assignArrayFamily(family);
			Assert.equals(i, atlas.arrayLayer);
			for (name in ["a", "b"]) atlas.addPixels(name, 4, 4, one.pixels, false);
		}
		pages[0].dispose();
		pages[1].clear();
		pages[2].evict("a", true);
		Assert.isNull(family.getTextureDataAt(0));
		for (i in 1...3) {
			Assert.equals(i, pages[i].arrayLayer);
			Assert.equals(pages[i].texture.data, family.getTextureDataAt(i));
			pages[i].dispose();
		}
		family.dispose();
	}

	/** Only what changed is sent, with the repeated edge when that is part of it. */
	public function testAPartSendsOnlyItself():Void {
		var rig = GlRig.open();
		if (rig == null) {
			Assert.pass();
			return;
		}
		var atlas = page(64, 64, 2), one = PictureFixture.numbered(20, 12), image = new Image(atlas.addPixels("a", 20, 12, one.pixels, false));
		var bitmap = texture(one).toBitmapData();
		rig.draw(image, 32, 16);
		for (part in [{at: new Rectangle(1, 1, 18, 10), all: false}, {at: new Rectangle(5, 4, 3, 2), all: false}, {at: new Rectangle(0, 4, 3, 2), all: true}, {at: new Rectangle(4, 0, 3, 2), all: true},
			{at: new Rectangle(17, 4, 3, 2), all: true}, {at: new Rectangle(4, 10, 3, 2), all: true}]) {
			atlas.updateBitmapDataRegion("a", bitmap, part.at);
			rig.draw(image, 32, 16);
			if (GlRig.COUNTS) Assert.isTrue(rig.last.textureBytes > 0 && rig.last.textureBytes <= (part.all ? 24 * 16 : part.at.width * part.at.height) * 4, '${part.at} sent ${rig.last.textureBytes} bytes');
			else Assert.pass();
		}
		image.dispose();
		atlas.dispose();
		rig.dispose();
	}

	/** Something that was drawn, and isn't in memory, can be packed too: as it is at that moment. */
	public function testWhatWasDrawnIsPacked():Void {
		var rig = GlRig.open();
		if (rig == null) {
			Assert.pass();
			return;
		}
		var atlas = page(32, 32, 1), kept = new Map<String, PictureFixture>(), drawn = new RenderTexture(null, 9, 6, true, true, 1), root = new Sprite();
		for (i in 0...2) {
			var one = PictureFixture.numbered(9, 6, null, i + 2), image = new Image(texture(one));
			root.addChild(image);
			rig.painter.renderToTarget(root, rig.context, drawn.renderTarget, 9, 6, new Matrix(), 1, 0, 1, true);
			root.removeChild(image);
			image.dispose();
			atlas.addTexture("p" + i, drawn);
			kept.set("p" + i, one);
		}
		ok(audit(atlas, kept, 1));
		drawn.dispose();
		atlas.dispose();
		rig.dispose();
	}

	/** Pages that are drawn on the card show the same as those written in memory. */
	public function testPagesOnTheCardShowTheSame():Void {
		var rig = GlRig.open();
		if (rig == null) {
			Assert.pass();
			return;
		}
		Assert.raises(() -> new DynamicTextureAtlas(null, new DynamicTextureAtlasOptions(32, 32, 1, 1, GPU)), StateError);
		for (padding in 0...3) for (scale in [1.0, 2.0]) {
			var atlas = new DynamicTextureAtlas(rig.runtime, new DynamicTextureAtlasOptions(64, 64, padding, scale, GPU)), kept = new Map<String, PictureFixture>(), said = 'padding $padding, scale $scale';
			for (i in 0...7) {
				var one = PictureFixture.numbered(6 + i * 2, 16 - i * 2, null, i % 6 + 1), source = texture(one, scale);
				if (i % 2 == 0) atlas.addTexture("p" + i, source) else atlas.addBitmapData("p" + i, source.toBitmapData());
				kept.set("p" + i, one);
			}
			seen(rig, atlas, kept, padding, scale, said);
			if (scale == 1) {
				for (i in [0, 3]) {
					atlas.evict("p" + i);
					kept.remove("p" + i);
				}
				Assert.isTrue(atlas.compact());
				seen(rig, atlas, kept, padding, scale, said + ", compacted");
			}
			var one = PictureFixture.numbered(4, 4);
			Assert.raises(() -> atlas.addPixels("x", 4, 4, one.pixels, false), ArgumentError);
			Assert.raises(() -> atlas.updateBitmapData("p1", texture(kept["p1"], scale).toBitmapData()), StateError);
			atlas.dispose();
		}
		Assert.equals(0, rig.error());
		rig.dispose();
	}

	/** Each picture as it is drawn, and again with the pixels beside it on the page, which must be its edge. **/
	function seen(rig:GlRig, atlas:DynamicTextureAtlas, kept:Map<String, PictureFixture>, padding:Int, scale:Float, said:String):Void {
		for (name => picture in kept) {
			var at = atlas.getTexture(name), unit = 1 / scale, region = at.region;
			for (border in [0, padding]) {
				var wide = new Rectangle(region.x - border * unit, region.y - border * unit, region.width + border * 2 * unit, region.height + border * 2 * unit);
				var image = new Image(new gx.textures.SubTexture(at.data, wide, null, at.rotated, at.flipX, at.flipY));
				image.textureSmoothing = TextureSmoothing.NONE;
				image.scaleX = image.scaleY = scale;
				var is = rig.draw(image, picture.width + border * 2, picture.height + border * 2), fault = PageAudit.unlike(is, PageAudit.argb(PageAudit.extruded(picture, border)));
				Assert.isNull(fault, '$said: $name with $border round it: $fault');
				image.dispose();
			}
		}
	}

	// -- What the tests are made with

	static function page(width:Int, height:Int, padding:Int, scale:Float = 1):DynamicTextureAtlas
		return new DynamicTextureAtlas(null, new DynamicTextureAtlasOptions(width, height, padding, scale));

	function texture(picture:PictureFixture, scale:Float = 1):Texture {
		var texture = Texture.fromPixels(picture.width, picture.height, picture.pixels.sub(0, picture.pixels.length), new TextureOptions(scale, false, false));
		made.push(texture);
		return texture;
	}

	/** Null if `atlas` has just `kept`, each whole and none on another; names of one picture may share, unless `apart` places are asked for. **/
	static function audit(atlas:DynamicTextureAtlas, kept:Map<String, PictureFixture>, border:Int, apart:Int = 0):Null<String> {
		var names = atlas.getNames(), places:Array<{name:String, at:Rectangle}> = [];
		if (names.length != Lambda.count(kept)) return 'it has $names';
		for (name in names) {
			if (!kept.exists(name)) return 'it has $name';
			var texture = atlas.getTexture(name), fault = texture.data != atlas.texture.data ? "it is of another page" : PageAudit.wrong(texture, kept[name], border);
			if (fault != null) return '$name: $fault';
			var at = PageAudit.pixelRegion(texture);
			at = new Rectangle(at.x - border, at.y - border, at.width + border * 2, at.height + border * 2);
			for (other in places) if (!(kept[other.name] == kept[name] && other.at.equals(at)) && at.x < other.at.right && other.at.x < at.right
				&& at.y < other.at.bottom && other.at.y < at.bottom) return '$name is on ${other.name}';
			if (!Lambda.exists(places, p -> p.at.equals(at))) places.push({name: name, at: at});
		}
		return apart > 0 && places.length != apart ? '${places.length} places, not $apart' : null;
	}

	static function ok(fault:Null<String>, ?said:String, ?pos:haxe.PosInfos):Void Assert.isNull(fault, '$said: $fault', pos);
}
