package gx.tools.build.internal;

import haxe.crypto.Crc32;
import haxe.io.Bytes;
import haxe.io.BytesBuffer;
import haxe.io.BytesOutput;

/**
 * A picture in memory, as straight RGBA rows from the top, and the PNG files it is read from and written to.
 *
 * The build tool runs on the Haxe interpreter, where Lime's image code doesn't, so this is plain Haxe.
 */
@:dox(hide)
class PngPicture
{
	private static inline final SIGNATURE:String = "89504e470d0a1a0a";

	public final width:Int;
	public final height:Int;
	public final pixels:Bytes;

	public function new(width:Int, height:Int, ?pixels:Bytes)
	{
		this.width = width;
		this.height = height;
		this.pixels = pixels != null ? pixels : Bytes.alloc(width * height * 4);
	}

	/**
	 * The rectangle from (`x`, `y`), `w` by `h`. Pixels outside this picture are clear.
	 */
	public function cut(x:Int, y:Int, w:Int, h:Int):PngPicture
	{
		var result = new PngPicture(w, h);
		var left = x < 0 ? -x : 0;
		var right = x + w > width ? width - x : w;
		if (right <= left) return result;
		for (row in 0...h)
		{
			var from = y + row;
			if (from < 0 || from >= height) continue;
			result.pixels.blit((row * w + left) * 4, pixels, (from * width + x + left) * 4, (right - left) * 4);
		}
		return result;
	}

	/** Reads a PNG file. Throws `PngUnsupported` for a kind it doesn't read, and a string for a broken file. */
	public static function decode(file:Bytes):PngPicture
	{
		if (file.length < 33 || file.sub(0, 8).toHex() != SIGNATURE) throw "it is not a PNG file";
		var header:Bytes = null, palette:Bytes = null, clear:Bytes = null;
		var data = new BytesBuffer();
		var at = 8;
		while (at + 8 <= file.length)
		{
			var length = int32(file, at);
			var type = file.getString(at + 4, 4);
			if (length < 0 || at + 12 + length > file.length) throw "it is cut short";
			switch (type)
			{
				case "IHDR": header = file.sub(at + 8, length);
				case "PLTE": palette = file.sub(at + 8, length);
				case "tRNS": clear = file.sub(at + 8, length);
				case "IDAT": data.addBytes(file, at + 8, length);
				case "IEND": break;
				case _:
			}
			at += 12 + length;
		}
		if (header == null || header.length != 13) throw "it has no header";

		var width = int32(header, 0), height = int32(header, 4);
		var depth = header.get(8), color = header.get(9);
		if (width <= 0 || height <= 0) throw "it has no size";
		if (depth == 16) throw new PngUnsupported("it has 16 bits a channel");
		if (header.get(12) != 0) throw new PngUnsupported("it is interlaced");
		var channels = switch (color)
		{
			case 0, 3: 1;
			case 2: 3;
			case 4: 2;
			case 6: 4;
			case _: throw "it has an unknown colour type";
		}
		if (color == 3 && palette == null) throw "it has no palette";

		var raw = haxe.zip.Uncompress.run(data.getBytes());
		var stride = (width * channels * depth + 7) >> 3;
		if (raw.length < (stride + 1) * height) throw "it is cut short";
		unfilter(raw, stride, height, (channels * depth + 7) >> 3);

		var picture = new PngPicture(width, height);
		for (y in 0...height)
		{
			var row = y * (stride + 1) + 1;
			if (color == 6) picture.pixels.blit(y * width * 4, raw, row, stride);
			else for (x in 0...width) picture.pixels.setInt32((y * width + x) * 4, pixelAt(raw, row, x, color, depth, palette, clear));
		}
		return picture;
	}

	private static function pixelAt(raw:Bytes, row:Int, x:Int, color:Int, depth:Int, palette:Bytes, clear:Bytes):Int
	{
		switch (color)
		{
			case 2:
				var r = raw.get(row + x * 3), g = raw.get(row + x * 3 + 1), b = raw.get(row + x * 3 + 2);
				var isClear = clear != null && clear.length >= 6 && r == clear.get(1) && g == clear.get(3) && b == clear.get(5);
				return rgba(r, g, b, isClear ? 0 : 255);
			case 4:
				var v = raw.get(row + x * 2);
				return rgba(v, v, v, raw.get(row + x * 2 + 1));
			case _:
		}
		var value = depth == 8 ? raw.get(row + x) : (raw.get(row + ((x * depth) >> 3)) >> (8 - depth - ((x * depth) & 7))) & ((1 << depth) - 1);
		if (color == 3)
		{
			if (value * 3 + 2 >= palette.length) throw "it uses a colour its palette lacks";
			var alpha = clear != null && value < clear.length ? clear.get(value) : 255;
			return rgba(palette.get(value * 3), palette.get(value * 3 + 1), palette.get(value * 3 + 2), alpha);
		}
		var isClear = clear != null && clear.length >= 2 && value == clear.get(1);
		var v = depth == 8 ? value : Std.int(value * 255 / ((1 << depth) - 1));
		return rgba(v, v, v, isClear ? 0 : 255);
	}

	private static inline function rgba(r:Int, g:Int, b:Int, a:Int):Int
	{
		return r | (g << 8) | (b << 16) | (a << 24);
	}

	private static function unfilter(raw:Bytes, stride:Int, height:Int, pixel:Int):Void
	{
		for (y in 0...height)
		{
			var row = y * (stride + 1) + 1;
			var above = row - stride - 1;
			switch (raw.get(row - 1))
			{
				case 0:
				case 1:
					for (i in pixel...stride) raw.set(row + i, raw.get(row + i) + raw.get(row + i - pixel) & 255);
				case 2:
					if (y > 0) for (i in 0...stride) raw.set(row + i, raw.get(row + i) + raw.get(above + i) & 255);
				case 3:
					for (i in 0...stride)
					{
						var left = i >= pixel ? raw.get(row + i - pixel) : 0;
						var up = y > 0 ? raw.get(above + i) : 0;
						raw.set(row + i, raw.get(row + i) + ((left + up) >> 1) & 255);
					}
				case 4:
					for (i in 0...stride)
					{
						var left = i >= pixel ? raw.get(row + i - pixel) : 0;
						var up = y > 0 ? raw.get(above + i) : 0;
						var corner = i >= pixel && y > 0 ? raw.get(above + i - pixel) : 0;
						raw.set(row + i, raw.get(row + i) + paeth(left, up, corner) & 255);
					}
				case _: throw "it has an unknown filter";
			}
		}
	}

	private static inline function paeth(left:Int, up:Int, corner:Int):Int
	{
		var dl = up - corner, du = left - corner, dc = left + up - corner - corner;
		if (dl < 0) dl = -dl;
		if (du < 0) du = -du;
		if (dc < 0) dc = -dc;
		return dl <= du && dl <= dc ? left : (du <= dc ? up : corner);
	}

	/** The picture as a PNG file, the same bytes every time. */
	public function encode():Bytes
	{
		var stride = width * 4;
		var rows = Bytes.alloc((stride + 1) * height);
		for (y in 0...height)
		{
			var at = y * (stride + 1), row = y * stride;
			var filter = cheapestFilter(row, stride, y);
			rows.set(at, filter);
			switch (filter)
			{
				case 1:
					rows.blit(at + 1, pixels, row, 4);
					for (i in 4...stride) rows.set(at + 1 + i, pixels.get(row + i) - pixels.get(row + i - 4) & 255);
				case 2:
					for (i in 0...stride) rows.set(at + 1 + i, pixels.get(row + i) - pixels.get(row + i - stride) & 255);
				case _:
					rows.blit(at + 1, pixels, row, stride);
			}
		}

		var header = new BytesOutput();
		header.bigEndian = true;
		header.writeInt32(width);
		header.writeInt32(height);
		header.writeByte(8);
		header.writeByte(6);
		header.writeByte(0);
		header.writeByte(0);
		header.writeByte(0);

		var file = new BytesOutput();
		file.write(Bytes.ofHex(SIGNATURE));
		writeChunk(file, "IHDR", header.getBytes());
		writeChunk(file, "IDAT", haxe.zip.Compress.run(rows, 9));
		writeChunk(file, "IEND", Bytes.alloc(0));
		return file.getBytes();
	}

	/** The filter whose row looks most compressible, judged from one pixel in four: 0 as it is, 1 from the left, 2 from above. */
	private function cheapestFilter(row:Int, stride:Int, y:Int):Int
	{
		var plain = 0, left = 0, up = 0, i = 4;
		while (i < stride)
		{
			for (channel in 0...4)
			{
				var value = pixels.get(row + i + channel);
				plain += size(value);
				left += size(value - pixels.get(row + i + channel - 4));
				if (y > 0) up += size(value - pixels.get(row + i + channel - stride));
			}
			i += 16;
		}
		if (y > 0 && up < plain && up <= left) return 2;
		return left < plain ? 1 : 0;
	}

	private static inline function size(value:Int):Int
	{
		var byte = value & 255;
		return byte < 128 ? byte : 256 - byte;
	}

	private static function writeChunk(file:BytesOutput, type:String, data:Bytes):Void
	{
		var named = Bytes.alloc(data.length + 4);
		named.blit(0, Bytes.ofString(type), 0, 4);
		named.blit(4, data, 0, data.length);
		file.bigEndian = true;
		file.writeInt32(data.length);
		file.write(named);
		file.writeInt32(Crc32.make(named));
	}

	private static inline function int32(bytes:Bytes, at:Int):Int
	{
		return (bytes.get(at) << 24) | (bytes.get(at + 1) << 16) | (bytes.get(at + 2) << 8) | bytes.get(at + 3);
	}
}

/** A PNG file that is whole, but of a kind `PngPicture` doesn't read. */
@:dox(hide)
class PngUnsupported
{
	public final reason:String;

	public function new(reason:String)
	{
		this.reason = reason;
	}

	public function toString():String
	{
		return reason;
	}
}
