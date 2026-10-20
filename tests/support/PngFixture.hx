package support;

import gx.assets.IAssetByteSource;
import haxe.crypto.Crc32;
import haxe.io.Bytes;
import haxe.io.BytesOutput;

/** Independent filtered scanlines and chunk framing; no production decoder helpers. */
class PngFixture {
	public static function pixels(width:Int, height:Int, channels:Int = 4, phase:Int = 0):Bytes {
		var bytes = Bytes.alloc(width * height * channels);
		for (i in 0...bytes.length) bytes.set(i, (i * 71 + (i >> 2) * 19 + 37 + phase * 43) & 255);
		return bytes;
	}
	public static function encode(width:Int, height:Int, channels:Int = 4, split:Int = 8192, ?raw:Bytes, phase:Int = 0):Bytes {
		var source = pixels(width, height, channels, phase), stride = width * channels;
		var filtered = Bytes.alloc((stride + 1) * height);
		for (y in 0...height) {
			var filter = y % 5; filtered.set(y * (stride + 1), filter);
			for (x in 0...stride) {
				var a = x >= channels ? source.get(y * stride + x - channels) : 0;
				var b = y > 0 ? source.get((y - 1) * stride + x) : 0;
				var c = x >= channels && y > 0 ? source.get((y - 1) * stride + x - channels) : 0;
				var prediction = switch (filter) {
					case 0: 0;
					case 1: a;
					case 2: b;
					case 3: Std.int((a + b) / 2);
					case _: var p = a + b - c, da = Math.abs(p - a), db = Math.abs(p - b), dc = Math.abs(p - c);
						da <= db && da <= dc ? a : db <= dc ? b : c;
				};
				filtered.set(y * (stride + 1) + x + 1, (source.get(y * stride + x) - prediction) & 255);
			}
		}
		var compressed = haxe.zip.Compress.run(raw != null ? raw : filtered, 6);
		var header = new BytesOutput(); header.bigEndian = true;
		header.writeInt32(width); header.writeInt32(height);
		header.writeByte(8); header.writeByte(channels == 3 ? 2 : 6);
		header.writeByte(0); header.writeByte(0); header.writeByte(0);
		var result = new BytesOutput();
		result.write(Bytes.ofHex("89504e470d0a1a0a")); result.write(chunk("IHDR", header.getBytes()));
		var at = 0;
		while (at < compressed.length) {
			var count = Std.int(Math.min(split, compressed.length - at));
			result.write(chunk("IDAT", compressed.sub(at, count))); at += count;
		}
		result.write(chunk("IEND", Bytes.alloc(0)));
		return result.getBytes();
	}
	public static function chunk(type:String, data:Bytes):Bytes {
		var result = new BytesOutput(); result.bigEndian = true;
		result.writeInt32(data.length); result.writeString(type); result.write(data);
		var crc = new Crc32(), name = Bytes.ofString(type);
		crc.update(name, 0, 4); crc.update(data, 0, data.length);
		result.writeInt32(crc.get()); return result.getBytes();
	}
	public static function replaceHeader(bytes:Bytes, at:Int, value:Int):Bytes {
		var copy = bytes.sub(0, bytes.length), data = bytes.sub(16, 13);
		data.set(at, value); copy.blit(8, chunk("IHDR", data), 0, 25); return copy;
	}
}

/** Test transport with honest fixture retention: only its read behavior models a native file. */
class PngSource implements IAssetByteSource {
	public var bytes:Bytes;
	public var closed:Int = 0;
	public var largestRead:Int = 0;
	public var readBytes:Int = 0;
	public var failReads:Bool = false;
	public var onRead:Int->Void;
	public var length(get, never):Int;
	function get_length():Int return bytes.length;
	public var streaming(get, never):Bool;
	function get_streaming():Bool return true;
	public function new(bytes:Bytes) this.bytes = bytes;
	public function readAt(offset:Int, destination:Bytes, at:Int, count:Int):Void {
		if (closed != 0 || failReads || offset < 0 || count > bytes.length - offset) throw "PNG test source read failed";
		largestRead = Std.int(Math.max(largestRead, count)); readBytes += count;
		destination.blit(at, bytes, offset, count);
		if (onRead != null) onRead(offset);
	}
	public function close():Void { if (closed == 0) closed++; }
}
