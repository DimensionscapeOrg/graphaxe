package gx.textures._internal;

import gx.assets.IAssetByteSource;
import gx.errors.StateError;
import gx.rendering.TextureUploadSpec;
import gx.textures.PngRowDecoder;
import gx.textures.PngRowDecoder.PngRowUnsupported;
import gx.textures.TextureOptions;
import haxe.crypto.Crc32;
import haxe.io.Bytes;

/** Fixed 33-byte IHDR probe. Borrows input; no decoder state, IDAT scan or retained byte buffer.
 * Used by both paced admission and the actual codec so supported layouts cannot drift apart.
 */
class PngHeader {
	public static inline var BYTE_LENGTH:Int = 33;
	public var spec(default, null):TextureUploadSpec;
	public var channels(default, null):Int;
	public var scratchBytes(default, null):Int;
	private function new() {}
	public static function read(input:IAssetByteSource, options:TextureOptions, maxScratchBytes:Int):PngHeader {
		if (!PngRowDecoder.supported) throw new PngRowUnsupported("Incremental PNG inflate is unavailable on this target.");
		if (input == null || !input.streaming) throw new PngRowUnsupported("PNG input cannot stream.");
		if (input.length < BYTE_LENGTH) throw new StateError("Truncated PNG header.");
		var bytes = Bytes.alloc(BYTE_LENGTH); input.readAt(0, bytes, 0, BYTE_LENGTH);
		var signature = [137,80,78,71,13,10,26,10];
		for (i in 0...8) if (bytes.get(i) != signature[i]) throw new StateError("Invalid PNG signature.");
		if (u32(bytes, 8) != 13 || bytes.getString(12, 4) != "IHDR") throw new StateError("PNG must start with a 13-byte IHDR.");
		var crc = new Crc32(); crc.update(bytes, 12, 17);
		if (crc.get() != u32(bytes, 29)) throw new StateError("PNG chunk CRC mismatch: IHDR");
		var width = u32(bytes, 16), height = u32(bytes, 20);
		if (width <= 0 || height <= 0 || width * 4.0 * height > 2147483647.0) throw new StateError("Invalid PNG dimensions.");
		if (bytes.get(26) != 0 || bytes.get(27) != 0) throw new StateError("Invalid PNG compression/filter method.");
		if (bytes.get(28) > 1) throw new StateError("Invalid PNG interlace method.");
		var type = bytes.get(25);
		if (bytes.get(24) != 8 || (type != 2 && type != 6) || bytes.get(28) != 0)
			throw new PngRowUnsupported("PNG rows require non-interlaced RGB8 or RGBA8.");
		var result = new PngHeader(); result.channels = type == 2 ? 3 : 4;
		var required = PngRowDecoder.INFLATER_RESERVATION + 2 * PngRowDecoder.INPUT_BYTES + 15 + 2.0 * width * result.channels;
		if (required > maxScratchBytes) throw new PngRowUnsupported("PNG row decoder exceeds its scratch reservation.");
		result.scratchBytes = Std.int(required);
		var resolved = options != null ? options.clone() : new TextureOptions(); resolved.premultipliedAlpha = false;
		result.spec = new TextureUploadSpec(width, height, resolved); return result;
	}
	static inline function u32(bytes:Bytes, at:Int):Int return (bytes.get(at) << 24) | (bytes.get(at + 1) << 16) | (bytes.get(at + 2) << 8) | bytes.get(at + 3);
}
