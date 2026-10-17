package gx.textures;

import gx.assets.IAssetByteSource;
import gx.assets.PackedTextureVariantFamily;
import gx.errors.AssetError;
import haxe.io.Bytes;

/**
 * Indexed reader for non-supercompressed 2D KTX2: RGBA8 UNORM, BC7, and ASTC LDR.
 * Construction reads only bounded metadata; readRows fills reusable caller-owned staging buffers.
 * This reader borrows the source. The caller closes it, including on parse/read failure.
 * Basis, supercompression, arrays, cubemaps, and unsupported color/orientation transforms fail
 * explicitly rather than being reinterpreted. File offsets are checked before allocation.
 */
class Ktx2Reader
{
	public var width(default, null):Int;
	public var height(default, null):Int;
	public var levelCount(get, never):Int;
	private function get_levelCount():Int return levels.length;
	/** RAW denotes RGBA8 pixels, not compressed blocks. */
	public var family(default, null):PackedTextureVariantFamily;
	public var premultipliedAlpha(default, null):Bool;
	public var internalFormat(default, null):Int = 0;
	public var blockWidth(default, null):Int = 1;
	public var blockHeight(default, null):Int = 1;
	public var blockBytes(default, null):Int = 4;
	private var source:IAssetByteSource;
	private var levels:Array<Ktx2Level> = [];

	public function new(source:IAssetByteSource, maxMetadataBytes:Int = 1048576)
	{
		if (source == null || maxMetadataBytes < 104) fail("Invalid source or metadata budget.");
		this.source = source;
		var header = read(0, 80);
		var identifier = [0xAB, 0x4B, 0x54, 0x58, 0x20, 0x32, 0x30, 0xBB, 13, 10, 26, 10];
		for (i in 0...12) if (header.get(i) != identifier[i]) fail("Invalid identifier.");
		var format = uint(header, 12);
		if (uint(header, 16) != 1) fail("Only byte/block types are supported.");
		width = uint(header, 20); height = uint(header, 24);
		if (width == 0 || height == 0 || uint(header, 28) != 0 || uint(header, 32) != 0 || uint(header, 36) != 1)
			fail("Only non-array 2D textures are supported.");
		var count = uint(header, 40);
		var maxLevels = 1; var extent = width > height ? width : height;
		while (extent > 1) { extent >>= 1; maxLevels++; }
		if (count == 0 || count > maxLevels) fail("Invalid or runtime-generated mip chain.");
		if (uint(header, 44) != 0 || uint64(header, 64) != 0 || uint64(header, 72) != 0)
			fail("Supercompression/Basis requires a codec not supported by this reader.");
		var model:Int;
		var transfer = 1;
		switch (format)
		{
			case 37: family = PackedTextureVariantFamily.RAW; model = 1;
			case 145, 146:
				family = PackedTextureVariantFamily.BC7; model = 134; blockWidth = blockHeight = 4; blockBytes = 16;
				internalFormat = format == 145 ? 0x8E8C : 0x8E8D; transfer = format == 145 ? 1 : 2;
			case _:
				if (format < 157 || format > 184) { fail("Unsupported vkFormat " + format + "."); return; }
				var sizes = [4,4, 5,4, 5,5, 6,5, 6,6, 8,5, 8,6, 8,8, 10,5, 10,6, 10,8, 10,10, 12,10, 12,12];
				var index = (format - 157) >> 1;
				family = PackedTextureVariantFamily.ASTC; model = 162; blockBytes = 16;
				blockWidth = sizes[index * 2]; blockHeight = sizes[index * 2 + 1];
				transfer = (format & 1) == 1 ? 1 : 2;
				internalFormat = (transfer == 1 ? 0x93B0 : 0x93D0) + index;
		}
		var indexEnd = 80 + count * 24;
		var dfdOffset = uint(header, 48); var dfdLength = uint(header, 52);
		var kvdOffset = uint(header, 56); var kvdLength = uint(header, 60);
		if (dfdLength < 28 || dfdOffset < indexEnd || (dfdOffset & 3) != 0
			|| dfdLength > maxMetadataBytes - indexEnd || kvdLength > maxMetadataBytes - indexEnd - dfdLength)
			fail("Invalid or over-budget metadata.");
		var dfd = read(dfdOffset, dfdLength);
		if (uint(dfd, 0) != dfdLength || uint(dfd, 4) != 0 || dfd.getUInt16(8) != 2
			|| dfd.getUInt16(10) != dfdLength - 4 || dfd.get(12) != model || dfd.get(14) != transfer
			|| dfd.get(13) > 1 || dfd.get(15) > 1 || dfd.get(16) != blockWidth - 1
			|| dfd.get(17) != blockHeight - 1 || dfd.get(18) != 0 || dfd.get(19) != 0 || dfd.get(20) != blockBytes)
			fail("Unsupported or inconsistent data format descriptor.");
		for (i in 21...28) if (dfd.get(i) != 0) fail("Multiple data planes are not supported.");
		if (family == PackedTextureVariantFamily.RAW)
		{
			if (dfdLength != 92) fail("Invalid RGBA8 descriptor size.");
			for (i in 0...4)
			{
				var p = 28 + i * 16;
				if (dfd.getUInt16(p) != i * 8 || dfd.get(p + 2) != 7 || dfd.get(p + 3) != (i == 3 ? 15 : i)
					|| uint(dfd, p + 8) != 0 || uint(dfd, p + 12) != 255)
					fail("Unsupported RGBA8 channel layout.");
				for (j in 4...8) if (dfd.get(p + j) != 0) fail("Unsupported sample position.");
			}
		}
		else
		{
			if (dfdLength != 44 || dfd.getUInt16(28) != 0 || dfd.get(30) != 127 || dfd.get(31) != 0
				|| dfd.getInt32(36) != 0 || dfd.getInt32(40) != -1)
				fail("Unsupported compressed sample layout.");
			for (i in 32...36) if (dfd.get(i) != 0) fail("Unsupported compressed sample position.");
		}
		premultipliedAlpha = dfd.get(15) == 1;
		var metadataEnd = dfdOffset + dfdLength;
		if (kvdLength != 0)
		{
			if (kvdOffset < metadataEnd || (kvdOffset & 3) != 0) fail("Overlapping key/value data.");
			parseKeys(read(kvdOffset, kvdLength));
			metadataEnd = kvdOffset + kvdLength;
		}
		else if (kvdOffset != 0) fail("Unexpected empty key/value offset.");
		var index = read(80, count * 24);
		var w = width; var h = height;
		for (i in 0...count)
		{
			var offset = uint64(index, i * 24); var length = uint64(index, i * 24 + 8);
			var expected:Float = Math.ceil(w / blockWidth) * 1.0 * Math.ceil(h / blockHeight) * blockBytes;
			if (expected > 2147483647.0 || length != expected || uint64(index, i * 24 + 16) != length
				|| offset < metadataEnd || offset % blockBytes != 0) fail("Invalid mip level size or alignment.");
			checkRange(offset, length);
			// KTX2 stores small levels first. Reject overlap without an O(levelCount squared) scan.
			if (i > 0 && offset + length > levels[i - 1].offset) fail("Overlapping or unordered mip levels.");
			levels.push(new Ktx2Level(w, h, offset, length));
			w = w > 1 ? w >> 1 : 1; h = h > 1 ? h >> 1 : 1;
		}
	}

	/** Returns immutable metadata; level zero is full resolution. */
	public function level(index:Int):Ktx2Level
	{
		if (index < 0 || index >= levels.length) fail("Mip level out of range.");
		return levels[index];
	}

	/** Reads pixel rows for RGBA8 or block rows for compressed formats. No allocation. */
	public function readRows(index:Int, firstRow:Int, rowCount:Int, destination:Bytes, destinationOffset:Int = 0):Void
	{
		var info = level(index);
		var rows = Std.int(Math.ceil(info.height / blockHeight));
		if (firstRow < 0 || rowCount < 0 || firstRow > rows - rowCount) fail("Block row range out of bounds.");
		var stride = Std.int(Math.ceil(info.width / blockWidth)) * blockBytes;
		source.readAt(info.offset + firstRow * stride, destination, destinationOffset, rowCount * stride);
	}

	/** Allocates only the selected level; lower-resolution payloads need not be read. */
	public function readLevel(index:Int):Bytes
	{
		var info = level(index);
		return read(info.offset, info.byteLength);
	}

	private function parseKeys(bytes:Bytes):Void
	{
		var offset = 0;
		var seen:Map<String, Bool> = [];
		while (offset < bytes.length)
		{
			if (bytes.length - offset < 4) fail("Truncated key/value data.");
			var count = uint(bytes, offset); offset += 4;
			if (count < 2 || count > bytes.length - offset) fail("Invalid key/value length.");
			var end = offset + count; var separator = offset;
			while (separator < end && bytes.get(separator) != 0) separator++;
			if (separator == offset || separator >= end) fail("Invalid key/value name.");
			var key = bytes.getString(offset, separator - offset);
			if (seen.exists(key)) fail("Duplicate key/value name.");
			seen.set(key, true);
			if (key == "KTXorientation" || key == "KTXswizzle")
			{
				var value = bytes.getString(separator + 1, end - separator - 1);
				if (StringTools.endsWith(value, "\x00")) value = value.substr(0, value.length - 1);
				if ((key == "KTXorientation" && value != "rd") || (key == "KTXswizzle" && value != "rgba"))
					fail("Unsupported " + key + " transform.");
			}
			offset = end + ((4 - (count & 3)) & 3);
			if (offset > bytes.length) fail("Truncated key/value padding.");
		}
	}
	private function read(offset:Int, count:Int):Bytes
	{
		checkRange(offset, count);
		var bytes = Bytes.alloc(count); source.readAt(offset, bytes, 0, count); return bytes;
	}
	private function checkRange(offset:Int, count:Int):Void
	{
		if (offset < 0 || count < 0 || offset > source.length - count) fail("Truncated or overflowing range.");
	}
	private static function uint(bytes:Bytes, offset:Int):Int
	{
		var value = bytes.getInt32(offset);
		if (value < 0) fail("Integer exceeds supported range.");
		return value;
	}
	private static function uint64(bytes:Bytes, offset:Int):Int
	{
		if (bytes.getInt32(offset + 4) != 0) fail("64-bit offset exceeds supported range.");
		return uint(bytes, offset);
	}
	private static function fail(message:String):Void throw new AssetError("KTX2: " + message);
}

/** One indexed image level (non-array, single-face subset). */
class Ktx2Level
{
	public var width(default, null):Int;
	public var height(default, null):Int;
	public var offset(default, null):Int;
	public var byteLength(default, null):Int;
	public function new(width:Int, height:Int, offset:Int, byteLength:Int)
	{
		this.width = width; this.height = height; this.offset = offset; this.byteLength = byteLength;
	}
}
