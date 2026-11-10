package gx.textures;

import haxe.io.Bytes;

/**
 * Writes the KTX2 files `Ktx2Reader` reads: one level of BC7 blocks, plain or with ZLIB supercompression, which
 * typically takes BC7 pages of sprites to between a quarter and an eighth of their size on disk. Inflating costs
 * about 45 ms per 4096x4096 page natively; `Ktx2Reader.readRows` spreads it over a streamed upload.
 */
class Ktx2Writer
{
	static inline var HEADER_BYTES:Int = 80;
	static inline var LEVEL_INDEX_BYTES:Int = 24;
	static inline var DFD_BYTES:Int = 44;

	/**
	 * A KTX2 file of `blocks`, the BC7 blocks of a `width` x `height` image (16 bytes per 4x4 block, rows of blocks top
	 * first), straight alpha, as `Bc7Encoder` makes them. With `zlibLevel` from 1 to 9 the blocks are supercompressed
	 * (6 is about as small as 9 at a quarter of the time); with 0 they are stored as they are.
	 */
	public static function bc7(blocks:Bytes, width:Int, height:Int, zlibLevel:Int = 6):Bytes
	{
		var expected = Bc7Encoder.blockBytes(width, height);
		if (width <= 0 || height <= 0 || blocks.length < expected) throw "blocks holds fewer than the image's BC7 blocks";
		var payload = blocks.length == expected ? blocks : blocks.sub(0, expected);
		var supercompress = zlibLevel > 0;
		if (supercompress) payload = deflate(payload, zlibLevel > 9 ? 9 : zlibLevel);
		var dataOffset = HEADER_BYTES + LEVEL_INDEX_BYTES + DFD_BYTES;
		// Plain BC7 levels are aligned to their 16-byte blocks; supercompressed ones need no alignment
		if (!supercompress) dataOffset = (dataOffset + 15) & ~15;
		var out = Bytes.alloc(dataOffset + payload.length);
		out.fill(0, dataOffset, 0);
		var identifier = [0xAB, 0x4B, 0x54, 0x58, 0x20, 0x32, 0x30, 0xBB, 13, 10, 26, 10];
		for (i in 0...12) out.set(i, identifier[i]);
		out.setInt32(12, 145); // VK_FORMAT_BC7_UNORM_BLOCK
		out.setInt32(16, 1); // type size
		out.setInt32(20, width);
		out.setInt32(24, height);
		out.setInt32(36, 1); // faces
		out.setInt32(40, 1); // levels
		out.setInt32(44, supercompress ? Ktx2Reader.SUPERCOMPRESSION_ZLIB : 0);
		out.setInt32(48, HEADER_BYTES + LEVEL_INDEX_BYTES);
		out.setInt32(52, DFD_BYTES);
		// Level 0: where, how many bytes stored, how many uncompressed
		out.setInt32(HEADER_BYTES, dataOffset);
		out.setInt32(HEADER_BYTES + 8, payload.length);
		out.setInt32(HEADER_BYTES + 16, expected);
		// Data format descriptor: one BC7 block of 4x4 texels, 16 bytes, linear, straight alpha
		var d = HEADER_BYTES + LEVEL_INDEX_BYTES;
		out.setInt32(d, DFD_BYTES);
		out.setUInt16(d + 8, 2); // version
		out.setUInt16(d + 10, DFD_BYTES - 4); // block size
		out.set(d + 12, 134); // KHR_DF_MODEL_BC7
		out.set(d + 13, 1); // BT.709 primaries
		out.set(d + 14, 1); // linear transfer
		out.set(d + 15, 0); // straight alpha
		out.set(d + 16, 3);
		out.set(d + 17, 3);
		// Bytes per plane: 0 when supercompressed, as KTX2 asks
		out.set(d + 20, supercompress ? 0 : 16);
		out.setUInt16(d + 28, 0); // bit offset
		out.set(d + 30, 127); // bit length - 1
		out.set(d + 31, 0); // BC7 colour channel
		out.setInt32(d + 36, 0); // sample lower
		out.setInt32(d + 40, -1); // sample upper
		out.blit(dataOffset, payload, 0, payload.length);
		return out;
	}

	private static function deflate(bytes:Bytes, level:Int):Bytes
	{
		#if (cpp || neko || hl || eval)
		return haxe.zip.Compress.run(bytes, level);
		#else
		throw "ZLIB supercompression needs a target with zlib (cpp, hl, neko or the interpreter)";
		#end
	}
}
