package gx.textures;

import gx.assets.IAssetByteSource;
import gx.errors.ArgumentError;
import gx.errors.StateError;
import gx.rendering.TextureUploadSpec;
import haxe.crypto.Crc32;
import haxe.io.Bytes;

/**
 * Sequential PNG scanlines through the public native zlib API. No renderer, filesystem, or worker
 * policy. Accepts static, non-interlaced RGB8/RGBA8; unsupported features throw PngRowUnsupported.
 * Owns its input, including constructor failure. Pixel rows are straight RGBA, like BitmapData.getPixels.
 */
class PngRowDecoder implements ITextureRowReader {
	public static inline var INPUT_BYTES:Int = 8192;
	/** Conservative reservation for native zlib state, not a measurement of allocator/process RSS. */
	public static inline var INFLATER_RESERVATION:Int = 131072;
	public static var supported(get, never):Bool;
	static function get_supported():Bool {
		#if ((cpp || neko) && !macro)
		return true;
		#else
		return false;
		#end
	}
	public var spec(default, null):TextureUploadSpec;
	/** Live Haxe byte-buffer capacity plus the native inflater reservation. Independent of height. */
	public var scratchBytes(default, null):Int;
	public var encodedBytesRead(default, null):Float = 0;
	public var ready(get, never):Bool;
	public var error(get, never):Dynamic;
	public var complete(default, null):Bool = false;
	var input:IAssetByteSource;
	var header:Bytes;
	var window:Bytes;
	var compressed:Bytes;
	var compressedAt:Int = 0;
	var scanline:Bytes;
	var previous:Bytes;
	var inflater:haxe.zip.Uncompress;
	var inflatedEnd:Bool = false;
	var offset:Int = 0;
	var chunkRemaining:Int = 0;
	var chunkType:String;
	var crc:Crc32;
	var metadataUsed:Int = 8;
	var metadataLimit:Int;
	var channels:Int;
	var nextRow:Int = 0;
	var closed:Bool = false;
	var failure:Dynamic;
	var seenPalette:Bool = false;
	var reservation:TextureDecoderBudget.TextureDecoderReservation;

	public function new(input:IAssetByteSource, ?options:TextureOptions, maxScratchBytes:Int = 1048576, metadataBytes:Int = 65536,
		?budget:TextureDecoderBudget) {
		this.input = input;
		metadataLimit = metadataBytes;
		try {
			if (!supported) throw new PngRowUnsupported("Incremental PNG inflate is unavailable on this target.");
			if (input == null || !input.streaming) throw new PngRowUnsupported("PNG input cannot stream.");
			if (maxScratchBytes < INFLATER_RESERVATION + 2 * INPUT_BYTES + 15)
				throw new PngRowUnsupported("PNG decoder has no scratch reservation available.");
			if (budget != null) {
				reservation = budget.tryReserve(INFLATER_RESERVATION + 2 * INPUT_BYTES + 15);
				if (reservation == null) throw new PngRowUnsupported("PNG decoder budget is busy.");
			}
			if (metadataBytes < 45) throw new ArgumentError("PNG metadata budget is too small.");
			header = Bytes.alloc(13);
			read(header, 0, 8);
			var signature = [137,80,78,71,13,10,26,10];
			for (i in 0...8) if (header.get(i) != signature[i]) fail("Invalid PNG signature.");
			nextChunk();
			if (chunkType != "IHDR" || chunkRemaining != 13) fail("PNG must start with a 13-byte IHDR.");
			chunkData(header, 0, 13);
			var width = u32(header, 0), height = u32(header, 4);
			var type = header.get(9), depth = header.get(8), interlace = header.get(12);
			var compression = header.get(10), filterMethod = header.get(11);
			endChunk();
			if (width <= 0 || height <= 0 || width * 4.0 * height > 2147483647.0) fail("Invalid PNG dimensions.");
			if (compression != 0 || filterMethod != 0) fail("Invalid PNG compression/filter method.");
			if (interlace > 1) fail("Invalid PNG interlace method.");
			if (depth != 8 || (type != 2 && type != 6) || interlace != 0)
				throw new PngRowUnsupported("PNG rows require non-interlaced RGB8 or RGBA8.");
			channels = type == 2 ? 3 : 4;
			var resolved = options != null ? options.clone() : new TextureOptions();
			resolved.premultipliedAlpha = false;
			spec = new TextureUploadSpec(width, height, resolved);
			// Two input windows allow a final short buffer without exposing stale bytes to execute().
			var required = INFLATER_RESERVATION + 2 * INPUT_BYTES + 15 + 2.0 * width * channels;
			if (required > maxScratchBytes) throw new PngRowUnsupported("PNG row decoder exceeds its scratch reservation.");
			scratchBytes = Std.int(required);
			if (this.reservation != null && !this.reservation.resize(scratchBytes))
				throw new PngRowUnsupported("PNG row decoder exceeds the shared decoder budget.");
			window = Bytes.alloc(INPUT_BYTES);
			scanline = Bytes.alloc(width * channels + 1);
			previous = Bytes.alloc(width * channels);
			while (true) {
				nextChunk();
				if (chunkType == "IDAT") break;
				skipAncillary(true);
			}
		} catch (error:Dynamic) { failure = error; close(); throw error; }
	}

	function get_ready():Bool return !closed && failure == null;
	function get_error():Dynamic return failure;

	/** Ordered, complete rows only. Final call also validates the zlib trailer and PNG tail. */
	public function readRows(row:Int, count:Int, destination:Bytes):Void {
		if (!ready) throw new StateError("PNG decoder is closed or failed.");
		try {
			if (row != nextRow || count <= 0 || count > spec.height - row || destination == null
				|| count * 1.0 * spec.rowBytes > destination.length) throw new ArgumentError("Invalid sequential PNG row request.");
			if (inflater == null) inflater = new haxe.zip.Uncompress(15);
			for (r in 0...count) {
				inflateInto(scanline);
				var filter = scanline.get(0);
				if (filter > 4) fail("Invalid PNG row filter.");
				for (i in 0...previous.length) {
					var left = i >= channels ? scanline.get(i + 1 - channels) : 0;
					var up = previous.get(i), upperLeft = i >= channels ? previous.get(i - channels) : 0;
					var prediction = switch (filter) {
						case 0: 0;
						case 1: left;
						case 2: up;
						case 3: (left + up) >> 1;
						case _: paeth(left, up, upperLeft);
					};
					scanline.set(i + 1, (scanline.get(i + 1) + prediction) & 255);
				}
				previous.blit(0, scanline, 1, previous.length);
				var at = r * spec.rowBytes;
				if (channels == 4) destination.blit(at, previous, 0, previous.length);
				else for (x in 0...spec.width) {
					for (c in 0...3) destination.set(at + x * 4 + c, previous.get(x * 3 + c));
					destination.set(at + x * 4 + 3, 255);
				}
				nextRow++;
			}
			if (nextRow == spec.height) finish();
		} catch (error:Dynamic) { failure = error; close(); throw error; }
	}

	function inflateInto(destination:Bytes):Void {
		var at = 0;
		while (at < destination.length) {
			if (inflatedEnd) fail("PNG image data ends early.");
			if (compressed == null || compressedAt == compressed.length) fillCompressed();
			var result = inflater.execute(compressed, compressedAt, destination, at);
			compressedAt += result.read; at += result.write; inflatedEnd = result.done;
			if (result.read == 0 && result.write == 0 && !result.done) fail("PNG inflate made no progress.");
		}
	}

	function fillCompressed():Void {
		var filled = 0;
		while (filled < window.length && chunkType == "IDAT") {
			if (chunkRemaining == 0) { endChunk(); nextChunk(); continue; }
			var amount = Std.int(Math.min(window.length - filled, chunkRemaining));
			chunkData(window, filled, amount); filled += amount;
		}
		compressed = filled == window.length ? window : window.sub(0, filled);
		compressedAt = 0;
	}

	function finish():Void {
		var extra = Bytes.alloc(1);
		while (!inflatedEnd) {
			if (compressed == null || compressedAt == compressed.length) fillCompressed();
			var result = inflater.execute(compressed, compressedAt, extra, 0);
			compressedAt += result.read; inflatedEnd = result.done;
			if (result.write != 0) fail("PNG image data exceeds its declared dimensions.");
			if (result.read == 0 && !result.done) fail("PNG zlib trailer is truncated.");
		}
		if (compressedAt != compressed.length) fail("PNG has trailing compressed data.");
		while (chunkType == "IDAT") {
			if (chunkRemaining != 0) fail("PNG has trailing IDAT data.");
			endChunk(); nextChunk();
		}
		while (chunkType != "IEND") { skipAncillary(false); nextChunk(); }
		if (chunkRemaining != 0) fail("Invalid PNG IEND length.");
		endChunk();
		if (offset != input.length) fail("PNG has bytes after IEND.");
		complete = true;
		inflater.close(); inflater = null;
	}

	function nextChunk():Void {
		read(header, 0, 8);
		chunkRemaining = u32(header, 0);
		if (chunkRemaining < 0 || chunkRemaining > input.length - offset - 4) fail("Truncated or oversized PNG chunk.");
		for (i in 4...8) { var c = header.get(i); if (!((c >= 65 && c <= 90) || (c >= 97 && c <= 122))) fail("Invalid PNG chunk name."); }
		if ((header.get(6) & 32) != 0) fail("Invalid PNG reserved chunk bit.");
		chunkType = header.getString(4, 4);
		metadataUsed += 12;
		if (chunkType != "IDAT") {
			if (chunkRemaining > metadataLimit - metadataUsed) throw new PngRowUnsupported("PNG metadata exceeds its bounded budget.");
			metadataUsed += chunkRemaining;
		}
		if (metadataUsed > metadataLimit) throw new PngRowUnsupported("PNG chunk framing exceeds its bounded budget.");
		crc = new Crc32(); crc.update(header, 4, 4);
	}
	function skipAncillary(beforeData:Bool):Void {
		if (chunkType == "PLTE" && beforeData && !seenPalette) {
			if (chunkRemaining == 0 || chunkRemaining > 768 || chunkRemaining % 3 != 0) fail("Invalid PNG palette.");
			seenPalette = true;
		} else {
			if ((chunkType.charCodeAt(0) & 32) == 0) fail("Unexpected critical PNG chunk: " + chunkType);
			if (chunkType == "tRNS" || chunkType == "acTL" || chunkType == "fcTL" || chunkType == "fdAT")
				throw new PngRowUnsupported("PNG transparency keys and animation use the whole-image loader.");
		}
		while (chunkRemaining > 0) chunkData(window, 0, Std.int(Math.min(window.length, chunkRemaining)));
		endChunk();
	}
	function chunkData(destination:Bytes, at:Int, count:Int):Void {
		read(destination, at, count); crc.update(destination, at, count); chunkRemaining -= count;
	}
	function endChunk():Void {
		read(header, 0, 4);
		if (u32(header, 0) != crc.get()) fail("PNG chunk CRC mismatch: " + chunkType);
	}
	function read(destination:Bytes, at:Int, count:Int):Void {
		if (offset < 0 || count < 0 || count > input.length - offset) fail("Truncated PNG input.");
		input.readAt(offset, destination, at, count); offset += count; encodedBytesRead += count;
	}
	static inline function u32(bytes:Bytes, at:Int):Int return (bytes.get(at) << 24) | (bytes.get(at + 1) << 16) | (bytes.get(at + 2) << 8) | bytes.get(at + 3);
	static function paeth(a:Int, b:Int, c:Int):Int {
		var p = a + b - c, pa = Math.abs(p - a), pb = Math.abs(p - b), pc = Math.abs(p - c);
		return pa <= pb && pa <= pc ? a : pb <= pc ? b : c;
	}
	static function fail(message:String):Void throw new StateError(message);
	public function close():Void {
		if (closed) return;
		closed = true;
		if (inflater != null) { inflater.close(); inflater = null; }
		window = null; compressed = null; scanline = null; previous = null; header = null;
		if (reservation != null) { reservation.release(); reservation = null; }
		if (input != null) { var old = input; input = null; old.close(); }
	}
}

/** A capability miss, as distinct from malformed/corrupt PNG data. */
class PngRowUnsupported extends StateError {
	public function new(message:String) super(message);
}
