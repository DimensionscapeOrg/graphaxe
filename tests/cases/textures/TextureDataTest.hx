package cases.textures;

import gx.assets.PackedTextureVariantFamily;
import gx.errors.ArgumentError;
import gx.errors.StateError;
import gx.math.Rectangle;
import gx.rendering.TextureHandle;
import gx.textures.CompressedTextureData;
import gx.textures.Texture;
import gx.textures.TextureArrayFamily;
import gx.textures.TextureData;
import gx.textures.TextureOptions;
import gx.textures.TexturePlacement;
import haxe.io.Bytes;
import support.CountingContext;
import support.PictureFixture;
import utest.Assert;
import utest.Test;

/** What is known of a texture's pixels, who holds them, and that everyone who has a copy can tell it is old. */
@:access(gx.textures.TextureData)
class TextureDataTest extends Test {
	public function testWhatItIsMadeOf():Void {
		var options = new TextureOptions(2, true, true), data = new TextureData(8, 4, Bytes.alloc(128), false, null, options);
		Assert.isFalse(data.premultipliedAlpha || data.options.premultipliedAlpha || data.disposed || data.isRenderTarget() || data.isCompressed() || data.isStoredBottomUp());
		// The caller's options are the caller's
		Assert.isTrue(options.premultipliedAlpha && data.options != options);
		Assert.equals(2.0, data.options.scale);
		Assert.equals(-1, data.arrayFamilyLayer);
		Assert.isTrue(new TextureData(1, 1).options.premultipliedAlpha);
		Assert.isFalse(new TextureData(1, 1).options.mipMapping);
		Assert.isFalse(new TextureData(1, 1, null, false).options.premultipliedAlpha);
	}

	/** Mip levels are made only where every side is a power of two, and compressed textures bring theirs. */
	public function testMipLevels():Void {
		for (size in [{w: 8, h: 4, is: true}, {w: 1, h: 1, is: true}, {w: 6, h: 4, is: false}, {w: 4, h: 6, is: false}, {w: 0, h: 4, is: false}, {w: 1024, h: 2, is: true}])
			Assert.equals(size.is, new TextureData(size.w, size.h, null, true, null, new TextureOptions(1, true)).usesMipMapping(), '${size.w} by ${size.h}');
		Assert.isFalse(new TextureData(8, 8, null, true, null, new TextureOptions(1, false)).usesMipMapping());
		var level = (side:Int) -> new CompressedTextureLevel(side, side, Bytes.alloc(16)), of = levels -> new TextureData(4, 4, null, false, null, new TextureOptions(1, true),
			new CompressedTextureData(PackedTextureVariantFamily.BC7, 0x8E8C, 4, 4, levels, "a.dds"));
		var one = of([level(4)]), two = of([level(4), level(2)]);
		Assert.isTrue(one.isCompressed() && !one.usesMipMapping() && !one.options.mipMapping);
		Assert.isTrue(two.usesMipMapping() && two.options.mipMapping);
	}

	/** Part of the pixels are replaced, nothing beside them, and who has a copy can tell. */
	public function testAPartIsReplaced():Void {
		var picture = PictureFixture.numbered(9, 7), part = PictureFixture.numbered(3, 2, null, 4), data = picture.texture().data, revision = data.contentRevision;
		for (at in [{x: 0, y: 0}, {x: 6, y: 5}, {x: 2, y: 3}]) {
			data.__updatePixelRegion(at.x, at.y, 3, 2, part.pixels);
			picture.paste(part, at.x, at.y);
			Assert.equals(0, picture.pixels.compare(data.pixels));
			Assert.isTrue(data.contentRevision > revision);
			Assert.isTrue(covers(data, revision, new Rectangle(at.x, at.y, 3, 2)));
			revision = data.contentRevision;
		}
		Assert.equals(0, picture.cut(1, 2, 5, 4).pixels.compare(data.__pixelRegionBytes(new Rectangle(1, 2, 5, 4))));
		var bytes = Bytes.alloc(24);
		for (bad in [[-1, 0, 3, 2], [0, -1, 3, 2], [7, 0, 3, 2], [0, 6, 3, 2], [0, 0, 0, 2], [0, 0, 3, 0], [0, 0, 2, 2], [0, 0, 3, 3]])
			Assert.raises(() -> data.__updatePixelRegion(bad[0], bad[1], bad[2], bad[3], bytes), ArgumentError, '$bad');
		Assert.raises(() -> data.__updatePixelRegion(0, 0, 3, 2, null), ArgumentError);
		for (none in [[0, 2], [3, 0]]) Assert.raises(() -> data.__updatePixelRegion(0, 0, none[0], none[1], Bytes.alloc(0)), ArgumentError, 'none, $none');
		Assert.equals(revision, data.contentRevision);
		Assert.equals(0, picture.pixels.compare(data.pixels));
		for (none in [new TextureData(4, 4), blocks()]) Assert.raises(() -> none.__updatePixelRegion(0, 0, 1, 1, Bytes.alloc(4)), StateError);
		data.__dispose();
		Assert.raises(() -> data.__updatePixelRegion(0, 0, 3, 2, bytes), StateError);
	}

	/** A picture is put on a page with its outermost pixels repeated around it, and nothing further out is touched. */
	public function testAPartWithItsEdge():Void {
		var part = PictureFixture.numbered(3, 2, null, 4);
		for (edge in 0...4) for (at in [[edge, edge], [12 - 3 - edge, 10 - 2 - edge], [4, 5]]) {
			if (at[0] < edge || at[0] + 3 + edge > 12 || at[1] < edge || at[1] + 2 + edge > 10) continue;
			var page = PictureFixture.numbered(12, 10), data = page.texture().data, revision = data.contentRevision;
			data.__writeWithEdge(at[0], at[1], 3, 2, part.pixels, edge);
			for (y in 0...10) for (x in 0...12) {
				var inX = x - at[0], inY = y - at[1], there = inX >= -edge && inX < 3 + edge && inY >= -edge && inY < 2 + edge;
				var should = there ? part.pixels.getInt32(((inY < 0 ? 0 : inY > 1 ? 1 : inY) * 3 + (inX < 0 ? 0 : inX > 2 ? 2 : inX)) * 4) : page.pixels.getInt32((y * 12 + x) * 4);
				if (data.pixels.getInt32((y * 12 + x) * 4) != should) Assert.fail('edge $edge at $at: pixel $x, $y');
			}
			Assert.isTrue(data.__dirtyPixelsSince(revision).equals(new Rectangle(at[0] - edge, at[1] - edge, 3 + edge * 2, 2 + edge * 2)));
		}
		var page = PictureFixture.numbered(12, 10), data = page.texture().data, revision = data.contentRevision;
		for (bad in [[1, 2, 3, 2, 2], [2, 1, 3, 2, 2], [8, 2, 3, 2, 2], [2, 7, 3, 2, 2], [-1, 0, 3, 2, 0], [10, 0, 3, 2, 0], [0, 9, 3, 2, 0], [2, 2, 2, 2, 1], [2, 2, 3, 3, 1]])
			Assert.raises(() -> data.__writeWithEdge(bad[0], bad[1], bad[2], bad[3], part.pixels, bad[4]), ArgumentError, '$bad');
		for (none in [[0, 2], [3, 0], [0, 0]]) Assert.raises(() -> data.__writeWithEdge(4, 4, none[0], none[1], Bytes.alloc(0), 0), ArgumentError, 'none, $none');
		Assert.raises(() -> data.__writeWithEdge(4, 4, 3, 2, null, 1), ArgumentError);
		Assert.equals(revision, data.contentRevision);
		Assert.equals(0, page.pixels.compare(data.pixels));
		for (none in [new TextureData(4, 4), blocks()]) Assert.raises(() -> none.__writeWithEdge(1, 1, 1, 1, Bytes.alloc(4), 0), StateError);
		data.__dispose();
		Assert.raises(() -> data.__writeWithEdge(2, 2, 3, 2, part.pixels, 1), StateError);
	}

	/** Part of one texture is copied to another, up to the last column and row of both. */
	public function testAPartIsCopied():Void {
		var from = PictureFixture.numbered(7, 6, null, 2), source = from.texture().data;
		for (one in [[0, 0, 0, 0, 7, 6], [4, 4, 6, 5, 3, 2], [0, 4, 6, 0, 3, 2], [2, 1, 1, 3, 1, 1]]) {
			var picture = PictureFixture.numbered(9, 7), data = picture.texture().data, revision = data.contentRevision;
			data.__copyPixelRegion(source, one[0], one[1], one[2], one[3], one[4], one[5]);
			picture.paste(from.cut(one[0], one[1], one[4], one[5]), one[2], one[3]);
			Assert.equals(0, picture.pixels.compare(data.pixels), '$one');
			Assert.isTrue(data.__dirtyPixelsSince(revision).equals(new Rectangle(one[2], one[3], one[4], one[5])));
		}
		var picture = PictureFixture.numbered(9, 7), data = picture.texture().data, revision = data.contentRevision;
		for (bad in [[-1, 0, 0, 0, 2, 2], [0, -1, 0, 0, 2, 2], [0, 0, -1, 0, 2, 2], [0, 0, 0, -1, 2, 2], [0, 0, 0, 0, 0, 2], [0, 0, 0, 0, 2, 0], [6, 0, 0, 0, 2, 2], [0, 5, 0, 0, 2, 2], [0, 0, 8, 0, 2, 2], [0, 0, 0, 6, 2, 2]])
			Assert.raises(() -> data.__copyPixelRegion(source, bad[0], bad[1], bad[2], bad[3], bad[4], bad[5]), ArgumentError, '$bad');
		Assert.raises(() -> data.__copyPixelRegion(new TextureData(4, 4), 0, 0, 0, 0, 2, 2), StateError);
		Assert.raises(() -> new TextureData(4, 4).__copyPixelRegion(source, 0, 0, 0, 0, 2, 2), StateError);
		Assert.equals(revision, data.contentRevision);
		Assert.equals(0, picture.pixels.compare(data.pixels));
		data.__dispose();
		Assert.raises(() -> data.__copyPixelRegion(source, 0, 0, 0, 0, 2, 2), StateError);
	}

	/**
	 * Whoever was up to date at some revision is told what to fetch, which takes in all that changed since, or that it
	 * must fetch everything. That holds after any number of changes.
	 */
	public function testWhatChangedSince():Void {
		var data = PictureFixture.numbered(32, 32).texture().data, lot = new support.Lot(3), past:Array<{revision:Int, at:Rectangle}> = [], parts = 0;
		for (step in 0...200) {
			var width = 1 + lot.below(6), height = 1 + lot.below(6), at = new Rectangle(lot.below(32 - width), lot.below(32 - height), width, height), before = data.contentRevision;
			if (lot.chance(2)) data.__updatePixelRegion(Std.int(at.x), Std.int(at.y), width, height, Bytes.alloc(width * height * 4));
			else data.__markContentUpdated(at);
			past.push({revision: before, at: at});
			for (from in [past.length - 1, past.length - 2, past.length - 10, past.length - 64, past.length - 66, 0]) if (from >= 0) {
				var since = data.__dirtyPixelsSince(past[from].revision);
				if (since == null) continue;
				parts++;
				for (change in past.slice(from)) Assert.isTrue(within(change.at, since), 'step $step from $from');
			}
			// Of the last change, just that
			Assert.isTrue(data.__dirtyPixelsSince(before).equals(at), 'step $step');
		}
		Assert.isTrue(parts > 600);
		// Replaced, everything is new
		var before = data.contentRevision;
		data.__replacePixels(16, 8, Bytes.alloc(512), true);
		Assert.isTrue(data.contentRevision > before && data.width == 16 && data.height == 8 && data.premultipliedAlpha && data.options.premultipliedAlpha);
		Assert.isNull(data.__dirtyPixelsSince(before));
		before = data.contentRevision;
		data.__updatePixelRegion(1, 1, 2, 2, Bytes.alloc(16));
		Assert.isTrue(data.__dirtyPixelsSince(before).equals(new Rectangle(1, 1, 2, 2)));
		Assert.isNull(data.__dirtyPixelsSince(before - 1));
		before = data.contentRevision;
		data.__markContentUpdated();
		Assert.isTrue(data.contentRevision > before);
		Assert.isNull(data.__dirtyPixelsSince(before));
		for (bad in [new Rectangle(-1, 0, 2, 2), new Rectangle(0, -1, 2, 2), new Rectangle(0, 0, 0, 2), new Rectangle(0, 0, 2, 0), new Rectangle(15, 0, 2, 2), new Rectangle(0, 7, 2, 2)])
			Assert.raises(() -> data.__markContentUpdated(bad), ArgumentError, '$bad');
		Assert.raises(() -> new TextureData(4, 4).__markContentUpdated(new Rectangle(0, 0, 1, 1)), ArgumentError);
		Assert.raises(() -> blocks().__markContentUpdated(new Rectangle(0, 0, 1, 1)), ArgumentError);
	}

	/** All of it at once is a part too, up to its last column and row. */
	public function testAllOfItIsAPart():Void {
		var data = PictureFixture.numbered(5, 3).texture().data, revision = data.contentRevision;
		data.__markContentUpdated(new Rectangle(0, 0, 5, 3));
		Assert.isTrue(data.contentRevision > revision && covers(data, revision, new Rectangle(0, 0, 5, 3)));
		for (bad in [new Rectangle(0, 0, 6, 3), new Rectangle(0, 0, 5, 4), new Rectangle(1, 0, 5, 3), new Rectangle(0, 1, 5, 3)])
			Assert.raises(() -> data.__markContentUpdated(bad), ArgumentError, '$bad');
	}

	/** A renderer that lets go takes what it knew the texture by with it, and leaves what another knows it by. */
	public function testWhatItIsKnownByGoesWithTheRenderer():Void {
		var data = PictureFixture.numbered(4, 4).texture().data, one = new HoldingContext(), two = new HoldingContext();
		var first = new TextureHandle(1, 4, 4), second = new TextureHandle(2, 4, 4);
		data.__registerContext(one, first);
		data.__registerContext(two, second);
		data.__unregisterContext(one, first);
		Assert.equals(second, data.__textureHandle);
		data.__unregisterContext(two, second);
		Assert.isNull(data.__textureHandle);
		data.__dispose();
	}

	/** Replacing pixels of any kind leaves plain ones, and what is gone stays gone. */
	public function testPixelsAreReplaced():Void {
		var data = blocks(), bytes = Bytes.alloc(16);
		data.__replacePixels(2, 2, bytes, false);
		Assert.isTrue(!data.isCompressed() && data.pixels == bytes && data.contentRevision == 1);
		data.__dispose();
		data.__replacePixels(2, 2, bytes, false);
		data.__markContentUpdated();
		Assert.isNull(data.pixels);
		Assert.equals(1, data.contentRevision);
	}

	/** Every renderer that has it is asked to let go of it, once, whatever order they came and went in. */
	public function testLettingGo():Void {
		var data = PictureFixture.numbered(4, 4).texture().data, contexts = [for (_ in 0...3) new HoldingContext()], family = new TextureArrayFamily("f");
		data.__registerContext(null);
		Assert.same([], data.__snapshotContexts());
		for (context in contexts) data.__registerContext(context);
		data.__registerContext(contexts[0]);
		Assert.equals(3, data.__snapshotContexts().length);
		data.__unregisterContext(contexts[0]);
		data.__unregisterContext(contexts[0]);
		Assert.equals(2, data.__snapshotContexts().length);
		Assert.isFalse(data.__snapshotContexts().indexOf(contexts[0]) >= 0);
		family.addTextureData(data);
		data.__dispose();
		data.__dispose();
		Assert.same([0, 1, 1], [for (context in contexts) context.released]);
		Assert.isTrue(data.disposed && data.pixels == null && data.compressed == null && data.arrayFamily == null);
		Assert.equals(-1, data.arrayFamilyLayer);
		Assert.same([], data.__snapshotContexts());
		Assert.isNull(family.getTextureDataAt(0));
		family.dispose();
	}

	/** What draws a texture from a copy elsewhere is told of all that makes the copy old, and of nothing else. */
	public function testACopyElsewhereIsTold():Void {
		var source = PictureFixture.numbered(4, 4).texture(), backing = PictureFixture.numbered(16, 16).texture(), told = 0;
		var data = source.data, family = new TextureArrayFamily("f");
		function news(count:Int, change:Void->Void, ?pos:haxe.PosInfos):Void {
			var placement = new TexturePlacement(data, backing, new Rectangle(0, 0, 4, 4), () -> told++);
			data.setPlacement(placement);
			told = 0;
			change();
			Assert.equals(count > 0, told > 0, 'told $told times', pos);
			placement.retire();
		}
		news(0, () -> data.automaticBatching = true);
		news(1, () -> data.automaticBatching = false);
		data.automaticBatching = true;
		news(0, () -> data.allowFamilyPlacement = false);
		news(1, () -> data.allowFamilyPlacement = true);
		news(0, () -> data.multiBatchPriority = 0);
		news(0, () -> data.multiBatchPriority = -3);
		news(1, () -> data.multiBatchPriority = 2);
		Assert.equals(2, data.multiBatchPriority);
		news(1, () -> data.__updatePixelRegion(0, 0, 1, 1, Bytes.alloc(4)));
		news(1, () -> data.__markContentUpdated());
		news(1, () -> data.__replacePixels(4, 4, Bytes.alloc(64), data.premultipliedAlpha));
		news(1, () -> family.addTextureData(data));
		Assert.raises(() -> data.setPlacement(new TexturePlacement(PictureFixture.numbered(4, 4).texture().data, backing, new Rectangle(0, 0, 4, 4))), ArgumentError);
		family.dispose();
		news(1, () -> data.__dispose());
		backing.dispose();
	}

	static function covers(data:TextureData, since:Int, at:Rectangle):Bool {
		var dirty = data.__dirtyPixelsSince(since);
		return dirty == null || within(at, dirty);
	}

	static function within(a:Rectangle, b:Rectangle):Bool return a.x >= b.x && a.y >= b.y && a.right <= b.right && a.bottom <= b.bottom;

	static function blocks():TextureData return new TextureData(4, 4, null, false, null, null,
		new CompressedTextureData(PackedTextureVariantFamily.BC7, 0x8E8C, 4, 4, [new CompressedTextureLevel(4, 4, Bytes.alloc(16))], "a.dds"));
}

private class HoldingContext extends CountingContext {
	public var released:Int = 0;

	public function new() super(0);

	override public function releaseTextureData(data:TextureData):Void released++;
}
