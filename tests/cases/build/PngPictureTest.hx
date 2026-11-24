package cases.build;

import gx.tools.build.internal.PngPicture;
import haxe.io.Bytes;
import haxe.io.BytesOutput;
import support.PngFixture;
import utest.Assert;
import utest.Test;

class PngPictureTest extends Test
{
	public function testReadsEveryFilter():Void
	{
		// The fixture filters each row a different way
		var picture = PngPicture.decode(PngFixture.encode(9, 11));
		var expected = PngFixture.pixels(9, 11);
		Assert.equals(9, picture.width);
		Assert.equals(11, picture.height);
		Assert.equals(0, picture.pixels.compare(expected));
	}

	public function testReadsColourWithoutAlpha():Void
	{
		var picture = PngPicture.decode(PngFixture.encode(5, 7, 3)), source = PngFixture.pixels(5, 7, 3);
		for (i in 0...35)
		{
			for (channel in 0...3) Assert.equals(source.get(i * 3 + channel), picture.pixels.get(i * 4 + channel));
			Assert.equals(255, picture.pixels.get(i * 4 + 3));
		}
		// One colour may stand for clear
		var keyed = PngPicture.decode(png(2, 1, 8, 2, [[10, 20, 30, 40, 50, 60]], [{type: "tRNS", bytes: [0, 40, 0, 50, 0, 60]}]));
		pixels([0xFF1E140A, 0x003C3228], keyed);
	}

	public function testReadsGreys():Void
	{
		pixels([0xFF000000, 0xFF808080, 0xFFFFFFFF], PngPicture.decode(png(3, 1, 8, 0, [[0, 128, 255]])));
		pixels([0x40101010, 0xFF202020], PngPicture.decode(png(2, 1, 8, 4, [[0x10, 0x40, 0x20, 0xFF]])));
		// Four, two and one bits to a grey
		pixels([0xFF000000, 0xFFFFFFFF, 0xFF888888], PngPicture.decode(png(3, 1, 4, 0, [[0x0F, 0x80]])));
		pixels([0xFF000000, 0xFF555555, 0xFFAAAAAA, 0xFFFFFFFF], PngPicture.decode(png(4, 1, 2, 0, [[0x1B]])));
		pixels([0xFFFFFFFF, 0xFF000000, 0xFFFFFFFF], PngPicture.decode(png(3, 1, 1, 0, [[0xA0]])));
		pixels([0x00808080, 0xFF000000], PngPicture.decode(png(2, 1, 8, 0, [[128, 0]], [{type: "tRNS", bytes: [0, 128]}])));
	}

	public function testReadsPalettes():Void
	{
		var palette = {type: "PLTE", bytes: [1, 2, 3, 4, 5, 6, 7, 8, 9]}, clear = {type: "tRNS", bytes: [0, 128]};
		var expected = [0x00030201, 0x80060504, 0xFF090807];
		pixels(expected, PngPicture.decode(png(3, 1, 8, 3, [[0, 1, 2]], [palette, clear])));
		pixels(expected, PngPicture.decode(png(3, 1, 4, 3, [[0x01, 0x20]], [palette, clear])));
		pixels(expected, PngPicture.decode(png(3, 1, 2, 3, [[0x18]], [palette, clear])));
		Assert.raises(() -> PngPicture.decode(png(1, 1, 8, 3, [[3]], [palette])));
		Assert.raises(() -> PngPicture.decode(png(1, 1, 8, 3, [[0]])));
	}

	public function testSaysWhatItDoesNotRead():Void
	{
		var file = PngFixture.encode(4, 4);
		Assert.raises(() -> PngPicture.decode(PngFixture.replaceHeader(file, 8, 16)), PngUnsupported);
		Assert.raises(() -> PngPicture.decode(PngFixture.replaceHeader(file, 12, 1)), PngUnsupported);
		Assert.raises(() -> PngPicture.decode(Bytes.ofString("not a picture, whatever its file is called")), String);
		Assert.raises(() -> PngPicture.decode(file.sub(0, file.length - 30)));
	}

	public function testWritesWhatItReads():Void
	{
		for (size in [[1, 1], [2, 9], [33, 17]])
		{
			var picture = new PngPicture(size[0], size[1], PngFixture.pixels(size[0], size[1]));
			// Rows that each filter suits best
			if (size[0] > 2) for (x in 0...size[0]) for (y in 0...size[1])
				if (y % 3 == 1) picture.pixels.setInt32((y * size[0] + x) * 4, x * 0x010101 + (7 << 24));
				else if (y % 3 == 2) picture.pixels.setInt32((y * size[0] + x) * 4, picture.pixels.getInt32(((y - 1) * size[0] + x) * 4));
			var file = picture.encode();
			var read = PngPicture.decode(file);
			Assert.equals(picture.width, read.width);
			Assert.equals(0, read.pixels.compare(picture.pixels));
			Assert.equals(0, file.compare(read.encode()));
		}
	}

	public function testKeepsToAPaletteWhenAsked():Void
	{
		var picture = new PngPicture(40, 30);
		for (i in 0...1200) picture.pixels.setInt32(i * 4, (i % 200) * 0x01020304);
		var file = picture.encode(true), read = PngPicture.decode(file);
		Assert.isTrue(read.hasPalette);
		Assert.equals(0, read.pixels.compare(picture.pixels));
		Assert.isFalse(PngPicture.decode(picture.encode()).hasPalette);
		Assert.equals(0, file.compare(read.encode(true)));
		// It holds 256 colours, and a picture with more doesn't use one
		for (i in 0...1200) picture.pixels.setInt32(i * 4, i % 256);
		Assert.isTrue(PngPicture.decode(picture.encode(true)).hasPalette);
		picture.pixels.setInt32(0, 256);
		read = PngPicture.decode(picture.encode(true));
		Assert.isFalse(read.hasPalette);
		Assert.equals(0, read.pixels.compare(picture.pixels));
	}

	public function testCutsPastItsEdgesAreClear():Void
	{
		var picture = new PngPicture(2, 2);
		for (i in 0...4) picture.pixels.setInt32(i * 4, i + 1);
		pixels([0, 0, 0, 0, 1, 2, 0, 3, 4], picture.cut(-1, -1, 3, 3));
		pixels([4, 0], picture.cut(1, 1, 2, 1));
		pixels([0], picture.cut(5, 5, 1, 1));
	}

	static function pixels(expected:Array<Int>, picture:PngPicture, ?pos:haxe.PosInfos):Void
	{
		Assert.same([for (value in expected) StringTools.hex(value, 8)],
			[for (i in 0...picture.width * picture.height) StringTools.hex(picture.pixels.getInt32(i * 4), 8)], pos);
	}

	/** A PNG file of the rows as they are, unfiltered. */
	static function png(width:Int, height:Int, depth:Int, color:Int, rows:Array<Array<Int>>, ?chunks:Array<{type:String, bytes:Array<Int>}>):Bytes
	{
		var header = new BytesOutput(), data = new BytesOutput(), file = new BytesOutput();
		header.bigEndian = true;
		header.writeInt32(width);
		header.writeInt32(height);
		for (value in [depth, color, 0, 0, 0]) header.writeByte(value);
		for (row in rows)
		{
			data.writeByte(0);
			for (value in row) data.writeByte(value);
		}
		file.write(Bytes.ofHex("89504e470d0a1a0a"));
		file.write(PngFixture.chunk("IHDR", header.getBytes()));
		for (chunk in (chunks != null ? chunks : []))
		{
			var bytes = Bytes.alloc(chunk.bytes.length);
			for (i in 0...chunk.bytes.length) bytes.set(i, chunk.bytes[i]);
			file.write(PngFixture.chunk(chunk.type, bytes));
		}
		file.write(PngFixture.chunk("IDAT", haxe.zip.Compress.run(data.getBytes(), 6)));
		file.write(PngFixture.chunk("IEND", Bytes.alloc(0)));
		return file.getBytes();
	}
}
