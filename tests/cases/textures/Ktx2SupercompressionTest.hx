package cases.textures;

import gx.assets.BytesAssetSource;
import gx.assets.PackedTextureVariantFamily;
import gx.textures.Bc7Encoder;
import gx.textures.CompressedTextureParser;
import gx.textures.Ktx2Reader;
import gx.textures.Ktx2Writer;
import haxe.io.Bytes;
import utest.Assert;
import utest.Test;

/**
	ZLIB-supercompressed KTX2: `Ktx2Writer` files and hand-made ones read back through `Ktx2Reader` whole, row by row
	(as a streamed upload reads them) and through the parser a reload uses. Targets without a compressor build the
	zlib stream from stored deflate blocks, which every inflater reads.
**/
class Ktx2SupercompressionTest extends Test
{
	public function testAPlainKtx2RoundTrips():Void
	{
		var blocks = pattern(64 * 16);
		var ktx = Ktx2Writer.bc7(blocks, 32, 32, 0);
		var reader = new Ktx2Reader(new BytesAssetSource(ktx));
		Assert.isFalse(reader.supercompressed);
		Assert.equals(PackedTextureVariantFamily.BC7, reader.family);
		Assert.equals(0, reader.readLevel(0).compare(blocks));
	}

	public function testASupercompressedLevelReadsWholeAndByRows():Void
	{
		var blocks = pattern(64 * 16);
		var reader = new Ktx2Reader(new BytesAssetSource(withZlib(Ktx2Writer.bc7(blocks, 32, 32, 0), storedZlib(blocks))));
		Assert.isTrue(reader.supercompressed);
		Assert.equals(blocks.length, reader.level(0).byteLength, "the level reports its uncompressed size");
		Assert.equals(0, reader.readLevel(0).compare(blocks));
		// Eight block rows of 128 bytes: forward a row at a time, then an earlier row, which starts the inflate over
		var row = Bytes.alloc(128);
		for (r in 0...8)
		{
			reader.readRows(0, r, 1, row);
			Assert.equals(0, row.compare(blocks.sub(r * 128, 128)), 'row $r');
		}
		reader.readRows(0, 2, 1, row);
		Assert.equals(0, row.compare(blocks.sub(256, 128)), "an earlier row again");
	}

	public function testTheReloadParserInflates():Void
	{
		var blocks = pattern(64 * 16);
		var parsed = CompressedTextureParser.parse(withZlib(Ktx2Writer.bc7(blocks, 32, 32, 0), storedZlib(blocks)), "page.ktx2");
		Assert.equals(PackedTextureVariantFamily.BC7, parsed.family);
		Assert.equals(32, parsed.width);
		Assert.equals(0, parsed.levels[0].bytes.compare(blocks));
	}

	public function testCorruptOrForeignSupercompressionIsRefused():Void
	{
		var blocks = pattern(64 * 16);
		var zlib = storedZlib(blocks);
		zlib.set(zlib.length - 1, zlib.get(zlib.length - 1) ^ 0xFF); // the checksum
		var corrupt = new Ktx2Reader(new BytesAssetSource(withZlib(Ktx2Writer.bc7(blocks, 32, 32, 0), zlib)));
		Assert.raises(() -> corrupt.readLevel(0));
		var zstd = withZlib(Ktx2Writer.bc7(blocks, 32, 32, 0), storedZlib(blocks));
		zstd.setInt32(44, 2);
		Assert.raises(() -> new Ktx2Reader(new BytesAssetSource(zstd)));
	}

	#if (cpp || neko || hl || eval)
	public function testTheEncoderWritesSupercompressedKtx2():Void
	{
		var rgba = Bytes.alloc(64 * 64 * 4);
		for (i in 0...64 * 64)
		{
			rgba.set(i * 4, (i * 7) & 255);
			rgba.set(i * 4 + 1, 128);
			rgba.set(i * 4 + 3, i < 2048 ? 255 : 0);
		}
		var dds = Bc7Encoder.encodeDds(rgba, 64, 64, gx.textures.Bc7Quality.FAST);
		var ktx = Bc7Encoder.encodeKtx2(rgba, 64, 64, gx.textures.Bc7Quality.FAST);
		var reader = new Ktx2Reader(new BytesAssetSource(ktx));
		Assert.isTrue(reader.supercompressed);
		Assert.isTrue(ktx.length < dds.length / 2, 'smaller: ${ktx.length} of ${dds.length}');
		Assert.equals(0, reader.readLevel(0).compare(dds.sub(Bc7Encoder.DDS_HEADER_BYTES, dds.length - Bc7Encoder.DDS_HEADER_BYTES)));
	}
	#end

	static function pattern(length:Int):Bytes
	{
		var bytes = Bytes.alloc(length);
		for (i in 0...length) bytes.set(i, (i * 31 + (i >> 4)) & 255);
		return bytes;
	}

	/** `plain`, a plain one-level KTX2, with its level replaced by `zlib` and marked ZLIB-supercompressed. */
	static function withZlib(plain:Bytes, zlib:Bytes):Bytes
	{
		var dataOffset = plain.getInt32(80);
		var out = Bytes.alloc(dataOffset + zlib.length);
		out.blit(0, plain, 0, dataOffset);
		out.blit(dataOffset, zlib, 0, zlib.length);
		out.setInt32(44, Ktx2Reader.SUPERCOMPRESSION_ZLIB);
		out.setInt32(88, zlib.length);
		out.set(80 + 24 + 20, 0); // bytes per plane: 0 when supercompressed
		return out;
	}

	/** A zlib stream of `data` in stored (uncompressed) deflate blocks. */
	static function storedZlib(data:Bytes):Bytes
	{
		var out = new haxe.io.BytesBuffer();
		out.addByte(0x78);
		out.addByte(0x01);
		var position = 0;
		do
		{
			var length = data.length - position > 65535 ? 65535 : data.length - position;
			out.addByte(position + length >= data.length ? 1 : 0);
			out.addByte(length & 0xFF);
			out.addByte(length >> 8);
			out.addByte(~length & 0xFF);
			out.addByte((~length >> 8) & 0xFF);
			out.addBytes(data, position, length);
			position += length;
		}
		while (position < data.length);
		var a = 1, b = 0;
		for (i in 0...data.length)
		{
			a = (a + data.get(i)) % 65521;
			b = (b + a) % 65521;
		}
		for (byte in [(b >> 8) & 0xFF, b & 0xFF, (a >> 8) & 0xFF, a & 0xFF]) out.addByte(byte);
		return out.getBytes();
	}
}
