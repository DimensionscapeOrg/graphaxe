package;

import format.png.Reader;
import format.png.Tools;
import haxe.io.Bytes;
import haxe.io.Eof;
import sys.io.File;

/**
	Prototype only: sequential, bounded-input PNG row decoding for RGBA8, non-interlaced files.
	Uses Haxe's internal InflateImpl to test whether a streaming decoder can feed row-sized output.
*/
class PngRgba8RowDecodeSpike
{
	public static inline var INPUT_BUFFER_BYTES = 8192;

	static function main():Void
	{
		var args = Sys.args();
		if (args.length != 1)
		{
			Sys.println("usage: haxe -cp tools/texture-streaming -lib lime -lib format -D format --run PngRgba8RowDecodeSpike <path.png>");
			Sys.exit(2);
		}

		var path = args[0];
		var source = new PngIdatInput(path);
		if (source.bitDepth != 8 || source.colorType != 6 || source.interlace != 0)
			throw 'Spike supports only RGBA8 non-interlaced PNGs (got bit depth ${source.bitDepth}, color type ${source.colorType}, interlace ${source.interlace}).';

		var width = source.width;
		var height = source.height;
		var rowBytes = width * 4;
		var scanline = Bytes.alloc(rowBytes + 1);
		var previous = Bytes.alloc(rowBytes);
		var row = Bytes.alloc(rowBytes);
		var decoded = Bytes.alloc(rowBytes * height);
		var inflater = new haxe.zip.InflateImpl(source);
		var filterCounts = [0, 0, 0, 0, 0];

		for (y in 0...height)
		{
			var produced = inflater.readBytes(scanline, 0, scanline.length);
			if (produced != scanline.length)
				throw 'Truncated PNG image data at row $y: expected ${scanline.length}, got $produced.';

			var filter = scanline.get(0);
			if (filter < 0 || filter > 4) throw 'Invalid PNG filter $filter at row $y.';
			filterCounts[filter]++;
			for (i in 0...rowBytes)
			{
				var left = if (i >= 4) row.get(i - 4) else 0;
				var up = if (y > 0) previous.get(i) else 0;
				var upperLeft = if (y > 0 && i >= 4) previous.get(i - 4) else 0;
				var predictor = switch (filter)
				{
					case 0: 0;
					case 1: left;
					case 2: up;
					case 3: (left + up) >> 1;
					case 4: paeth(left, up, upperLeft);
					default: throw 'Invalid PNG filter $filter at row $y.';
				};
				var value = (scanline.get(i + 1) + predictor) & 0xFF;
				row.set(i, value);
				decoded.set(y * rowBytes + i, value);
			}
			previous.blit(0, row, 0, rowBytes);
		}
		var extraOutput = Bytes.alloc(1);
		if (inflater.readBytes(extraOutput, 0, 1) != 0)
			throw "PNG expands to more image data than its declared dimensions.";
		source.close();

		// The reference follows Lime's synchronous fallback: format.png.Reader + Tools.extract32.
		// Lime's Image.fromFile applies this same decode and converts the returned BGRA bytes to RGBA.
		var referenceBytes = File.getBytes(path);
		var png = new Reader(new haxe.io.BytesInput(referenceBytes)).read();
		var reference = Tools.extract32(png);
		var header = Tools.getHeader(png);
		if (header.width != width || header.height != height)
			throw "Reference dimensions disagree with the row decoder.";

		// format.png's extract32 output is BGRA in this Lime version; Image.fromFile swaps B/R.
		var mismatchCount = 0;
		var firstMismatch = -1;
		for (i in 0...decoded.length)
		{
			var referenceIndex = i - (i % 4) + switch (i % 4)
			{
				case 0: 2;
				case 2: 0;
				default: i % 4;
			};
			if (decoded.get(i) != reference.get(referenceIndex))
			{
				if (firstMismatch < 0) firstMismatch = i;
				mismatchCount++;
			}
		}

		var decoderScratchUpperBound = 2 * 65536 + INPUT_BUFFER_BYTES + scanline.length + previous.length + row.length + extraOutput.length;
		Sys.println('RGBA8 row decode: ${width}x$height, byte parity mismatches=$mismatchCount');
		Sys.println('PNG filters exercised (0-4): ${filterCounts.join(", ")}; IDAT chunks: ${source.idatChunkCount}');
		Sys.println('Decoder scratch upper bound (excluding final pixel output and OS file buffering): $decoderScratchUpperBound bytes');
		Sys.println('Full decoded output retained for parity check: ${decoded.length} bytes');
		if (mismatchCount > 0)
		{
			var referenceIndex = firstMismatch - (firstMismatch % 4) + (firstMismatch % 4 == 0 ? 2 : firstMismatch % 4 == 2 ? 0 : firstMismatch % 4);
			Sys.println('First mismatch at byte $firstMismatch: got ${decoded.get(firstMismatch)}, expected ${reference.get(referenceIndex)}');
			Sys.exit(1);
		}
	}

	static function paeth(a:Int, b:Int, c:Int):Int
	{
		var p = a + b - c;
		var pa = Std.int(Math.abs(p - a));
		var pb = Std.int(Math.abs(p - b));
		var pc = Std.int(Math.abs(p - c));
		return if (pa <= pb && pa <= pc) a else if (pb <= pc) b else c;
	}
}

private class PngIdatInput extends haxe.io.Input
{
	public var width(default, null):Int;
	public var height(default, null):Int;
	public var bitDepth(default, null):Int;
	public var colorType(default, null):Int;
	public var interlace(default, null):Int;
	public var idatChunkCount(default, null):Int = 0;

	var file:haxe.io.Input;
	var inputBuffer:Bytes;
	var bufferPosition = 0;
	var bufferLength = 0;
	var chunkRemaining = 0;
	var currentIsIdat = false;
	var finished = false;

	public function new(path:String)
	{
		file = File.read(path, true);
		inputBuffer = Bytes.alloc(PngRgba8RowDecodeSpike.INPUT_BUFFER_BYTES);
		for (expected in [137, 80, 78, 71, 13, 10, 26, 10])
			if (file.readByte() != expected) throw "Invalid PNG signature.";

		var sawHeader = false;
		while (!currentIsIdat)
		{
			var length = readU32(file);
			var type = file.readString(4);
			if (type == "IHDR")
			{
				if (length != 13) throw "Invalid PNG IHDR length.";
				width = readU32(file);
				height = readU32(file);
				bitDepth = file.readByte();
				colorType = file.readByte();
				var compression = file.readByte();
				var filter = file.readByte();
				interlace = file.readByte();
				if (compression != 0 || filter != 0) throw "Unsupported PNG compression or filter method.";
				sawHeader = true;
				readAndDiscard(file, 4); // IHDR CRC
			}
			else
			{
				if (type == "IDAT")
				{
					if (!sawHeader) throw "PNG IDAT precedes IHDR.";
					chunkRemaining = length;
					currentIsIdat = true;
					idatChunkCount++;
				}
				else
				{
					readAndDiscard(file, length + 4);
					if (type == "IEND") throw "PNG ended without IDAT data.";
				}
			}
		}
	}

	override public function readByte():Int
	{
		if (bufferPosition >= bufferLength && !fillBuffer()) throw new Eof();
		return inputBuffer.get(bufferPosition++);
	}

	override public function readBytes(destination:Bytes, position:Int, length:Int):Int
	{
		var copied = 0;
		while (copied < length)
		{
			if (bufferPosition >= bufferLength && !fillBuffer()) break;
			var count = Std.int(Math.min(length - copied, bufferLength - bufferPosition));
			destination.blit(position + copied, inputBuffer, bufferPosition, count);
			bufferPosition += count;
			copied += count;
		}
		return copied;
	}

	override public function close():Void
	{
		file.close();
	}

	function fillBuffer():Bool
	{
		while (!finished)
		{
			if (chunkRemaining == 0)
			{
				readAndDiscard(file, 4); // IDAT CRC
				var nextLength = readU32(file);
				var nextType = file.readString(4);
				if (nextType != "IDAT")
				{
					finished = true;
					return false;
				}
				chunkRemaining = nextLength;
				idatChunkCount++;
			}

			var count = Std.int(Math.min(inputBuffer.length, chunkRemaining));
			file.readFullBytes(inputBuffer, 0, count);
			chunkRemaining -= count;
			bufferPosition = 0;
			bufferLength = count;
			return count > 0;
		}
		return false;
	}

	static function readU32(input:haxe.io.Input):Int
	{
		return (input.readByte() << 24) | (input.readByte() << 16) | (input.readByte() << 8) | input.readByte();
	}

	static function readAndDiscard(input:haxe.io.Input, count:Int):Void
	{
		var buffer = Bytes.alloc(1024);
		var remaining = count;
		while (remaining > 0)
		{
			var block = Std.int(Math.min(remaining, buffer.length));
			input.readFullBytes(buffer, 0, block);
			remaining -= block;
		}
	}
}
