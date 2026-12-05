package cases.textures;

import gx.assets.PackedTextureVariantFamily;
import gx.errors.ArgumentError;
import gx.textures.CompressedTextureData;
import gx.textures.Texture;
import gx.textures.TextureArrayFamily;
import gx.textures.TextureData;
import gx.textures.TextureOptions;
import haxe.io.Bytes;
import support.CountingContext;
import utest.Assert;
import utest.Test;

/** Which textures may be layers of one array, and that a texture and its array always agree on where it is. */
class TextureArrayFamilyTest extends Test {
	static inline final BC7 = 0x8E8C;

	var family:TextureArrayFamily;
	var made:Array<Texture>;

	function setup():Void {
		family = new TextureArrayFamily("f");
		made = [];
	}

	function teardown():Void {
		for (texture in made) texture.dispose();
		family.dispose();
	}

	public function testAnEmptyFamily():Void {
		Assert.equals("f", family.id);
		Assert.equals(0, family.layerCount);
		Assert.equals(-1, family.width);
		Assert.equals(-1, family.height);
		Assert.isTrue(family.premultipliedAlpha);
		Assert.isFalse(family.mipMapping);
		Assert.isFalse(family.isCompressedFamily());
		Assert.isNull(family.getTextureDataAt(0));
		Assert.isNull(family.getTextureDataAt(-1));
		Assert.equals(0, family.trimEmptyTail());
		refused(() -> new TextureArrayFamily(""));
		refused(() -> new TextureArrayFamily(null));
		refused(() -> family.addTexture(null));
		refused(() -> family.addTextureData(null));
	}

	/** The first member says what the others must be, and one that is refused is in no array and leaves it as it was. */
	public function testMembersAreAlike():Void {
		var first = raw(8, 4);
		Assert.equals(0, family.addTexture(first));
		Assert.equals(8, family.width);
		Assert.equals(4, family.height);
		Assert.isFalse(family.premultipliedAlpha || family.mipMapping || family.isCompressedFamily());
		for (other in [raw(4, 4), raw(8, 8), raw(8, 4, true), raw(8, 4, false, true), blocks(8, 4)]) {
			refused(() -> family.addTexture(other));
			Assert.isNull(other.data.arrayFamily);
			Assert.equals(-1, other.data.arrayFamilyLayer);
		}
		Assert.equals(1, family.layerCount);
		Assert.equals(1, family.addTexture(raw(8, 4)));
		var smooth = new TextureArrayFamily("smooth");
		smooth.addTexture(raw(8, 8, true, true));
		Assert.isTrue(smooth.premultipliedAlpha && smooth.mipMapping);
		refused(() -> smooth.addTexture(raw(8, 8, true)));
		smooth.dispose();
	}

	public function testCompressedMembersAreAlike():Void {
		family.addTexture(blocks(8, 8, [8, 4]));
		Assert.isTrue(family.isCompressedFamily());
		Assert.equals(PackedTextureVariantFamily.BC7, family.compressedFamily);
		Assert.equals(BC7, family.compressedInternalFormat);
		Assert.equals(80, family.compressedBytesPerLayer);
		Assert.equals(2, family.compressedMipLevelCount);
		Assert.same([8, 4], family.compressedLevelWidths);
		Assert.same([8, 4], family.compressedLevelHeights);
		Assert.same([64, 16], family.compressedLevelByteSizes);
		Assert.isTrue(family.mipMapping);
		Assert.equals(1, family.addTexture(blocks(8, 8, [8, 4])));
		var level = (w:Int, h:Int, size:Int) -> new CompressedTextureLevel(w, h, Bytes.alloc(size));
		var others = [
			blocks(8, 8), raw(8, 8), blocks(8, 8, [8, 4], BC7 + 1), blocks(8, 8, [8, 4], BC7, PackedTextureVariantFamily.ASTC), blocks(8, 8, [8, 4, 2]),
			// As many bytes in all, but shared out in another way
			of(8, 8, [level(8, 8, 48), level(4, 4, 32)]), of(8, 8, [level(8, 8, 64), level(2, 8, 16)]), of(8, 8, [level(8, 8, 64), level(4, 8, 16)]),
			of(8, 8, [level(8, 8, 64), level(4, 4, 32)])
		];
		for (i => other in others) {
			Assert.raises(() -> family.addTexture(other), ArgumentError, 'number $i was taken');
			Assert.isNull(other.data.arrayFamily);
		}
		Assert.equals(2, family.layerCount);
		// Once emptied and let go it can be anything again
		family.dispose();
		Assert.isFalse(family.isCompressedFamily());
		Assert.equals(0, family.layerCount);
		Assert.equals(-1, family.width);
		Assert.same([0, -1, 0, 0, 0, 0], [family.compressedBytesPerLayer, family.compressedInternalFormat, family.compressedMipLevelCount, family.compressedLevelWidths.length,
			family.compressedLevelHeights.length, family.compressedLevelByteSizes.length]);
		Assert.equals(0, family.addTexture(raw(4, 4)));
		Assert.equals(4, family.width);
	}

	/** The lowest layer that is free is the next one taken, a layer can be asked for, and nobody is moved. */
	public function testLayers():Void {
		var textures = [for (_ in 0...5) raw(8, 8)];
		for (i in 0...3) Assert.equals(i, family.addTexture(textures[i]));
		agree();
		Assert.equals(5, family.addTexture(textures[3], 5));
		Assert.equals(6, family.layerCount);
		Assert.isNull(family.getTextureDataAt(4));
		Assert.isNull(family.getTextureDataAt(6));
		agree();
		family.removeTexture(textures[1]);
		Assert.isNull(textures[1].data.arrayFamily);
		Assert.equals(-1, textures[1].data.arrayFamilyLayer);
		Assert.equals(6, family.layerCount);
		Assert.equals(1, family.addTexture(textures[4]));
		agree();
		// One put where another is takes its place, and the other is in no array
		family.addTexture(textures[1], 0);
		Assert.isNull(textures[0].data.arrayFamily);
		Assert.equals(textures[1].data, family.getTextureDataAt(0));
		agree();
		// Only what is empty at the end can go
		family.removeTexture(textures[3]);
		Assert.equals(3, family.trimEmptyTail());
		Assert.equals(3, family.layerCount);
		Assert.equals(0, family.trimEmptyTail());
		family.removeTexture(textures[4]);
		Assert.equals(0, family.trimEmptyTail());
		agree();
		// What isn't in it can't be taken out of it
		var other = new TextureArrayFamily("other"), theirs = raw(8, 8);
		other.addTexture(theirs);
		family.removeTexture(theirs);
		family.removeTexture(null);
		family.removeTextureData(null);
		family.removeTexture(textures[0]);
		Assert.equals(other, theirs.data.arrayFamily);
		Assert.equals(theirs.data, other.getTextureDataAt(0));
		// One that joins another array leaves the one it was in
		other.addTexture(textures[2]);
		Assert.equals(other, textures[2].data.arrayFamily);
		Assert.isNull(family.getTextureDataAt(2));
		other.dispose();
		Assert.isNull(theirs.data.arrayFamily);
		Assert.isFalse(theirs.data.disposed);
	}

	/** A texture that is let go of leaves its layer free. */
	public function testALetGoTextureLeaves():Void {
		var a = raw(8, 8), b = raw(8, 8);
		family.addTexture(a);
		family.addTexture(b);
		var data = a.data;
		a.dispose();
		Assert.isNull(family.getTextureDataAt(0));
		Assert.isNull(data.arrayFamily);
		Assert.equals(-1, data.arrayFamilyLayer);
		Assert.equals(b.data, family.getTextureDataAt(1));
		Assert.equals(0, family.addTexture(raw(8, 8)));
	}

	/** Many at once: all of them or none. */
	public function testMembersAddedTogether():Void {
		var three = [for (_ in 0...3) raw(8, 8).data], taken = raw(8, 8), gone = raw(8, 8), goneData = gone.data;
		new TextureArrayFamily("another").addTexture(taken);
		gone.dispose();
		var bad:Array<Array<TextureData>> = [null, [], [three[0], null], [three[0], three[0]], [three[0], taken.data], [three[0], goneData], [three[0], raw(4, 8).data]];
		for (i => list in bad) Assert.raises(() -> family.addTextureDataBatch(list), ArgumentError, 'list $i');
		Assert.equals(0, family.layerCount);
		Assert.equals(-1, family.width);
		for (data in three) Assert.isNull(data.arrayFamily);
		family.addTextureDataBatch(three);
		Assert.equals(3, family.layerCount);
		Assert.equals(8, family.width);
		for (i => data in three) Assert.isTrue(family.getTextureDataAt(i) == data && data.arrayFamilyLayer == i);
		agree();
		// The list is the caller's still
		three.pop();
		Assert.equals(3, family.layerCount);
		refused(() -> family.addTextureDataBatch([raw(8, 8).data]));
		var emptied = new TextureArrayFamily("emptied"), one = raw(8, 8);
		emptied.addTexture(one);
		emptied.removeTexture(one);
		emptied.trimEmptyTail();
		refused(() -> emptied.addTextureDataBatch([raw(8, 8).data]));
		emptied.dispose();
	}

	/** A renderer that has a member hears of each change to the array once, and of nothing when nothing changed. */
	public function testRenderersAreTold():Void {
		var context = new FamilyContext(0), a = raw(8, 8), b = raw(8, 8), c = raw(8, 8);
		@:privateAccess a.data.__registerContext(context);
		family.addTexture(a);
		Assert.same(["f"], context.take());
		family.addTexture(b);
		Assert.same(["f"], context.take());
		family.addTexture(c, 4);
		Assert.same(["f"], context.take());
		family.removeTexture(c);
		Assert.same(["f"], context.take());
		family.removeTexture(c);
		Assert.same([], context.take());
		Assert.equals(3, family.trimEmptyTail());
		Assert.same(["f"], context.take());
		Assert.equals(0, family.trimEmptyTail());
		Assert.same([], context.take());
		family.dispose();
		Assert.same(["f"], context.take());
		@:privateAccess b.data.__registerContext(context);
		family.addTextureDataBatch([a.data, b.data]);
		Assert.same(["f"], context.take());
		// Pixels that change are news too
		@:privateAccess b.data.__updatePixelRegion(1, 1, 2, 2, Bytes.alloc(16));
		Assert.same(["f"], context.take());
	}

	function agree(?pos:haxe.PosInfos):Void {
		for (layer in 0...family.layerCount) {
			var data = family.getTextureDataAt(layer);
			if (data != null) Assert.isTrue(data.arrayFamily == family && data.arrayFamilyLayer == layer, 'layer $layer', pos);
		}
		for (texture in made) if (texture.data != null && texture.data.arrayFamily == family)
			Assert.equals(texture.data, family.getTextureDataAt(texture.data.arrayFamilyLayer), pos);
	}

	function raw(width:Int, height:Int, premultiplied:Bool = false, mips:Bool = false):Texture
		return keep(Texture.fromPixels(width, height, Bytes.alloc(width * height * 4), new TextureOptions(1, mips, premultiplied)));

	/** `sizes`: the side of each level, or just the whole. **/
	function blocks(width:Int, height:Int, ?sizes:Array<Int>, format:Int = BC7, ?kind:PackedTextureVariantFamily):Texture {
		var levels = sizes == null ? [new CompressedTextureLevel(width, height, Bytes.alloc(Std.int(Math.max(16, width * height))))]
			: [for (size in sizes) new CompressedTextureLevel(size, size, Bytes.alloc(Std.int(Math.max(16, size * size))))];
		return of(width, height, levels, format, kind);
	}

	function of(width:Int, height:Int, levels:Array<CompressedTextureLevel>, format:Int = BC7, ?kind:PackedTextureVariantFamily):Texture {
		var data = new CompressedTextureData(kind != null ? kind : PackedTextureVariantFamily.BC7, format, width, height, levels, "a.dds");
		return keep(new Texture(new TextureData(width, height, null, false, null, new TextureOptions(1, false, false), data)));
	}

	function keep(texture:Texture):Texture {
		made.push(texture);
		return texture;
	}

	static function refused(call:Void->Void, ?pos:haxe.PosInfos):Void Assert.raises(call, ArgumentError, pos);
}

private class FamilyContext extends CountingContext {
	var told:Array<String> = [];

	override public function invalidateTextureArrayFamily(family:TextureArrayFamily):Void told.push(family.id);

	public function take():Array<String> {
		var now = told;
		told = [];
		return now;
	}
}
