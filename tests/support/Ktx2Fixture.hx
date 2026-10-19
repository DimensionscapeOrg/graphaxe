package support;

import haxe.io.Bytes;

/** Small independently assembled spec-layout fixtures. Production cooking uses Khronos' tool. */
class Ktx2Fixture
{
	/** Distinct RGBA texels and alpha modes for pixel/row/array transport oracles. */
	public static function rgbaColors(width:Int,height:Int,pma:Bool=false,colorPhase:Int=0):Bytes {
		var bytes=rgba(width,height,1),offset=bytes.getInt32(80),dfd=bytes.getInt32(48);
		bytes.set(dfd+15,pma ? 1 : 0);
		for(y in 0...height)for(x in 0...width) {
			var at=offset+(y*width+x)*4,alpha=96+(x+y)%160;
			var channels=[(x*17+colorPhase*73)&255,(y*31+colorPhase*47)&255,(x*7+y*11+colorPhase*97)&255];
			for(i in 0...3)bytes.set(at+i,pma ? Std.int(channels[i]*alpha/255) : channels[i]);
			bytes.set(at+3,alpha);
		}
		return bytes;
	}
	/** Tiny RGBA PNG fixture, with no color-space transformations or metadata. */
	public static function png():Bytes
	{
		var result = new haxe.io.BytesOutput(); result.bigEndian = true;
		result.write(haxe.crypto.Base64.decode("iVBORw0KGgo="));
		var header = new haxe.io.BytesOutput(); header.bigEndian = true;
		header.writeInt32(8); header.writeInt32(4); header.writeByte(8); header.writeByte(6);
		header.writeByte(0); header.writeByte(0); header.writeByte(0);
		chunk(result, "IHDR", header.getBytes());
		var rows = new haxe.io.BytesOutput();
		for (y in 0...4)
		{
			rows.writeByte(0);
			for (x in 0...8)
			{
				rows.writeByte(x * 31); rows.writeByte(y * 63); rows.writeByte(71);
				rows.writeByte((x + y) * 23);
			}
		}
		chunk(result, "IDAT", haxe.zip.Compress.run(rows.getBytes(), 1));
		chunk(result, "IEND", Bytes.alloc(0)); return result.getBytes();
	}
	private static function chunk(output:haxe.io.BytesOutput, name:String, bytes:Bytes):Void
	{
		var payload = new haxe.io.BytesOutput(); payload.writeString(name); payload.write(bytes);
		output.writeInt32(bytes.length); output.write(payload.getBytes());
		output.writeInt32(haxe.crypto.Crc32.make(payload.getBytes()));
	}
	/** Known-color BC7 mode-six blocks, not a production image encoder. Odd endpoints share P=1.
	 * Layout: Khronos Data Format Specification, BPTC mode table and endpoint ordering.
	 */
	public static function bc7Colors(width:Int, height:Int, levels:Int = 1, srgb:Bool = false, colorPhase:Int = 0):Bytes
	{
		var bytes = rgba(width, height, levels, srgb ? 146 : 145);
		for (level in 0...levels)
		{
			var offset = bytes.getInt32(80 + level * 24), length = bytes.getInt32(88 + level * 24);
			bytes.fill(offset, length, 0);
			for (block in 0...Std.int(length / 16))
			{
				var bit = (offset + block * 16) * 8;
				function put(value:Int, count:Int):Void
				{
					for (i in 0...count) { var p = bit++; if ((value & (1 << i)) != 0) bytes.set(p >> 3, bytes.get(p >> 3) | (1 << (p & 7))); }
				}
				put(64, 7); // Mode 6: one subset, RGBA endpoints, four-bit indices.
				for (value in [65 + ((block + colorPhase) % 3) * 32, 129, 193 - ((block + colorPhase) % 3) * 32, 255])
				{ put(value >> 1, 7); put(value >> 1, 7); }
				put(1, 1); put(1, 1); // Equal endpoints; all-zero interpolation indices.
			}
		}
		return bytes;
	}
	public static function rgba(width:Int = 8, height:Int = 4, levels:Int = 4, format:Int = 37):Bytes
	{
		var compressed = format != 37;
		var block = compressed ? 4 : 1, blockHeight = block;
		var astc = format >= 157 && format <= 184;
		if (astc)
		{
			var sizes = [4,4, 5,4, 5,5, 6,5, 6,6, 8,5, 8,6, 8,8, 10,5, 10,6, 10,8, 10,10, 12,10, 12,12];
			var index = (format - 157) >> 1; block = sizes[index * 2]; blockHeight = sizes[index * 2 + 1];
		}
		var bytesPerBlock = compressed ? 16 : 4;
		var dfdSize = compressed ? 44 : 92;
		var dfdOffset = 80 + levels * 24;
		var cursor = dfdOffset + dfdSize;
		cursor += (bytesPerBlock - cursor % bytesPerBlock) % bytesPerBlock;
		var offsets:Array<Int> = []; var sizes:Array<Int> = [];
		for (i in 0...levels)
		{
			var w = Std.int(Math.max(1, width >> i)); var h = Std.int(Math.max(1, height >> i));
			sizes.push(Std.int(Math.ceil(w / block) * Math.ceil(h / blockHeight)) * bytesPerBlock);
			offsets.push(0);
		}
		var i = levels;
		while (--i >= 0)
		{
			cursor += (bytesPerBlock - cursor % bytesPerBlock) % bytesPerBlock;
			offsets[i] = cursor; cursor += sizes[i];
		}
		var result = Bytes.alloc(cursor);
		var signature = [0xAB,0x4B,0x54,0x58,0x20,0x32,0x30,0xBB,13,10,26,10];
		for (i in 0...12) result.set(i, signature[i]);
		result.setInt32(12, format); result.setInt32(16, 1);
		result.setInt32(20, width); result.setInt32(24, height);
		result.setInt32(36, 1); result.setInt32(40, levels);
		result.setInt32(48, dfdOffset); result.setInt32(52, dfdSize);
		result.setInt32(dfdOffset, dfdSize); result.setUInt16(dfdOffset + 8, 2);
		result.setUInt16(dfdOffset + 10, dfdSize - 4);
		result.set(dfdOffset + 12, astc ? 162 : (compressed ? 134 : 1));
		result.set(dfdOffset + 14, format == 146 || (astc && (format & 1) == 0) ? 2 : 1);
		result.set(dfdOffset + 16, block - 1); result.set(dfdOffset + 17, blockHeight - 1);
		result.set(dfdOffset + 20, bytesPerBlock);
		for (i in 0...(compressed ? 1 : 4))
		{
			var p = dfdOffset + 28 + i * 16;
			result.setUInt16(p, i * 8); result.set(p + 2, compressed ? 127 : 7);
			result.set(p + 3, compressed ? 0 : (i == 3 ? 15 : i));
			result.setInt32(p + 12, compressed ? -1 : 255);
		}
		for (i in 0...levels)
		{
			result.setInt32(80 + i * 24, offsets[i]);
			result.setInt32(88 + i * 24, sizes[i]); result.setInt32(96 + i * 24, sizes[i]);
			for (p in 0...sizes[i]) result.set(offsets[i] + p, (p + i * 31) & 255);
		}
		return result;
	}
}
