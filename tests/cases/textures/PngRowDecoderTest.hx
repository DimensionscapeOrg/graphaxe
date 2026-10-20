package cases.textures;

import gx.textures.PngRowDecoder;
import gx.textures.PngRowDecoder.PngRowUnsupported;
import haxe.io.Bytes;
import support.PngFixture;
import support.PngFixture.PngSource;
import utest.Assert;
import utest.Test;

class PngRowDecoderTest extends Test {
	public function testFiltersRgbAlphaAndChunkBoundaries():Void {
		if (!PngRowDecoder.supported) { Assert.isFalse(PngRowDecoder.supported); return; }
		for (channels in [3, 4]) for (width in [1, 9, 1024]) for (split in [1, 17, 8192]) {
			var bytes = PngFixture.encode(width, 10, channels, split), input = new PngSource(bytes);
			var decoder = new PngRowDecoder(input), expected = PngFixture.pixels(width, 10, channels);
			var rows = Bytes.alloc(width * 4 * 2);
			Assert.isFalse(decoder.spec.premultipliedAlpha);
			for (y in 0...5) {
				decoder.readRows(y * 2, 2, rows);
				for (i in 0...rows.length) {
					var pixel = Std.int(i / 4), channel = i % 4;
					Assert.equals(channel == 3 && channels == 3 ? 255 : expected.get((y * 2 * width + pixel) * channels + channel), rows.get(i));
				}
			}
			Assert.isTrue(decoder.complete); Assert.equals(bytes.length, decoder.encodedBytesRead);
			Assert.isTrue(input.largestRead <= PngRowDecoder.INPUT_BYTES);
			decoder.close(); decoder.close(); Assert.equals(1, input.closed);
		}
	}
	public function testHeightDoesNotIncreaseDecoderReservation():Void {
		if (!PngRowDecoder.supported) { Assert.isFalse(PngRowDecoder.supported); return; }
		var small = new PngRowDecoder(new PngSource(PngFixture.encode(32, 5)));
		var source = new PngSource(PngFixture.encode(32, 8192)), large = new PngRowDecoder(source);
		Assert.equals(small.scratchBytes, large.scratchBytes);
		Assert.isTrue(large.scratchBytes < 160000);
		var row = Bytes.alloc(128);
		for (y in 0...8192) large.readRows(y, 1, row);
		Assert.isTrue(large.complete); Assert.isTrue(source.largestRead <= 8192);
		small.close(); large.close();
	}
	public function testUnsupportedAndInvalidRequestsCloseOwnership():Void {
		if (!PngRowDecoder.supported) {
			var source = new PngSource(Bytes.alloc(0));
			Assert.raises(function() new PngRowDecoder(source), PngRowUnsupported); Assert.equals(1, source.closed); return;
		}
		var bytes = PngFixture.encode(4, 5);
		for (variant in [PngFixture.replaceHeader(bytes, 8, 16), PngFixture.replaceHeader(bytes, 9, 3), PngFixture.replaceHeader(bytes, 12, 1)]) {
			var source = new PngSource(variant);
			Assert.raises(function() new PngRowDecoder(source), PngRowUnsupported); Assert.equals(1, source.closed);
		}
		var source = new PngSource(bytes);
		Assert.raises(function() new PngRowDecoder(source, null, 100)); Assert.equals(1, source.closed);
		source = new PngSource(bytes); var decoder = new PngRowDecoder(source);
		Assert.raises(function() decoder.readRows(1, 1, Bytes.alloc(16))); Assert.equals(1, source.closed);
		decoder.close(); Assert.equals(1, source.closed);
	}
	public function testCorruptCrcTruncationAndExpandedLength():Void {
		if (!PngRowDecoder.supported) { Assert.isFalse(PngRowDecoder.supported); return; }
		var bytes = PngFixture.encode(4, 5);
		var corrupt:Array<Bytes> = [];
		for (at in [29, bytes.length - 13, bytes.length - 1]) {
			var copy = bytes.sub(0, bytes.length); copy.set(at, copy.get(at) ^ 1); corrupt.push(copy);
		}
		for (length in [0, 7, 30, bytes.length - 1]) corrupt.push(bytes.sub(0, length));
		corrupt.push(PngFixture.encode(4, 5, 4, 17, Bytes.alloc(3)));
		corrupt.push(PngFixture.encode(4, 5, 4, 17, Bytes.alloc(86)));
		// Valid PNG CRC around a bad zlib Adler-32 must still fail.
		var compressed = bytes.sub(41, bytes.length - 57);
		compressed.set(compressed.length - 1, compressed.get(compressed.length - 1) ^ 1);
		var out = new haxe.io.BytesOutput(); out.write(bytes.sub(0, 33));
		out.write(PngFixture.chunk("IDAT", compressed)); out.write(PngFixture.chunk("IEND", Bytes.alloc(0)));
		corrupt.push(out.getBytes());
		// A second valid zlib stream must not be accepted after the image stream.
		out = new haxe.io.BytesOutput(); out.write(bytes.sub(0, 33));
		var doubled = new haxe.io.BytesOutput(); doubled.write(bytes.sub(41, bytes.length - 57)); doubled.write(compressed);
		out.write(PngFixture.chunk("IDAT", doubled.getBytes())); out.write(PngFixture.chunk("IEND", Bytes.alloc(0)));
		corrupt.push(out.getBytes());
		out = new haxe.io.BytesOutput(); out.write(bytes); out.writeByte(0); corrupt.push(out.getBytes());
		for (data in corrupt) {
			var source = new PngSource(data), decoder:PngRowDecoder = null;
			Assert.raises(function() { decoder = new PngRowDecoder(source); decoder.readRows(0, 5, Bytes.alloc(80)); });
			Assert.equals(1, source.closed);
			if (decoder != null) { Assert.isFalse(decoder.complete); decoder.close(); }
		}
	}
	public function testMetadataAndAncillaryPolicy():Void {
		if (!PngRowDecoder.supported) { Assert.isFalse(PngRowDecoder.supported); return; }
		var bytes = PngFixture.encode(4, 5);
		for (name in ["tEXt", "PLTE", "tRNS", "acTL", "ABCD"]) {
			var out = new haxe.io.BytesOutput(); out.write(bytes.sub(0, 33));
			out.write(PngFixture.chunk(name, Bytes.alloc(6))); out.write(bytes.sub(33, bytes.length - 33));
			var source = new PngSource(out.getBytes());
			if (name == "tEXt" || name == "PLTE") {
				var decoder = new PngRowDecoder(source); decoder.readRows(0, 5, Bytes.alloc(80));
				Assert.isTrue(decoder.complete); decoder.close();
			} else Assert.raises(function() new PngRowDecoder(source));
			Assert.equals(1, source.closed);
		}
		var out = new haxe.io.BytesOutput(); out.write(bytes.sub(0, 33));
		out.write(PngFixture.chunk("tEXt", Bytes.alloc(70000))); out.write(bytes.sub(33, bytes.length - 33));
		var source = new PngSource(out.getBytes());
		Assert.raises(function() new PngRowDecoder(source), PngRowUnsupported);
		Assert.isTrue(source.readBytes < 100); Assert.equals(1, source.closed);
		// A repeated sequence of tiny chunks cannot evade the aggregate metadata ceiling.
		source = new PngSource(PngFixture.encode(128, 10, 4, 1));
		var decoder:PngRowDecoder = null;
		Assert.raises(function() { decoder = new PngRowDecoder(source, null, 1048576, 104); decoder.readRows(0, 10, Bytes.alloc(5120)); });
		Assert.equals(1, source.closed);
	}
}
