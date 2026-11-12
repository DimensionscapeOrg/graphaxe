package cases.textures;

import gx.assets.BytesAssetSource;
import gx.assets.IAssetByteSource;
import gx.assets.PackedTextureVariantFamily;
import gx.textures.CompressedTextureData;
import gx.textures.CompressedTextureData.CompressedTextureLevel;
import gx.textures.CompressedTextureParser;
import gx.textures.Texture;
import gx.textures.TextureArrayFamily;
import gx.textures.TextureData;
import gx.textures.TextureOptions;
import haxe.io.Bytes;
import utest.Assert;
import utest.Test;

class CompressedPayloadReleaseTest extends Test {
	public function testDeferredDdsReadsOnlyTheHeaderUntilBytesAreNeeded():Void {
		var bytes = dds(), source = new CountedDdsSource(bytes);
		var payload = CompressedTextureParser.parseDdsHeader(source, "page.dds");
		Assert.equals(148, source.readBytes);
		Assert.equals(2, payload.levels.length);
		Assert.equals(80, payload.totalBytes);
		Assert.equals(64, payload.levels[0].byteLength);
		Assert.equals(16, payload.levels[1].byteLength);
		Assert.equals(4, payload.levels[1].width);
		Assert.isNull(payload.levels[0].bytes);
		Assert.isNull(payload.levels[1].bytes);
		Assert.isFalse(payload.bytesResident);
		Assert.isFalse(payload.ensureBytes());
		source.close();

		var reloads = 0;
		payload.setReloader(function() {
			reloads++;
			var input = new CountedDdsSource(bytes);
			var fresh = CompressedTextureParser.parseDdsSource(input, "page.dds");
			Assert.equals(bytes.length, input.readBytes);
			input.close();
			return fresh;
		});
		Assert.isTrue(payload.ensureBytes());
		Assert.equals(1, reloads);
		Assert.equals(0, bytes.sub(148, 64).compare(payload.levels[0].bytes));
		Assert.equals(0, bytes.sub(212, 16).compare(payload.levels[1].bytes));
		// A later upload (including context recovery) can read the same blocks again.
		Assert.isTrue(payload.releaseBytes());
		Assert.equals(80, payload.totalBytes);
		Assert.isTrue(payload.ensureBytes());
		Assert.equals(2, reloads);
	}

	public function testDeferredDdsStillRejectsTruncatedFilesBeforeUpload():Void {
		var bytes = dds(), source = new CountedDdsSource(bytes.sub(0, bytes.length - 1));
		Assert.raises(() -> CompressedTextureParser.parseDdsHeader(source, "truncated.dds"));
		Assert.equals(148, source.readBytes);
		source.close();
		source = new CountedDdsSource(bytes.sub(0, 147));
		Assert.raises(() -> CompressedTextureParser.parseDdsHeader(source, "short-header.dds"));
		Assert.equals(0, source.readBytes);
		source.close();
	}

	public function testReleasedBytesComeBackFromTheReloaderWithTheirLayout():Void {
		var payload = bc7(8, 8, 1);
		var original = payload.levels[0].bytes;
		Assert.isFalse(payload.reloadable);
		Assert.isFalse(payload.releaseBytes());
		Assert.isTrue(payload.bytesResident);

		var reloads = 0;
		payload.setReloader(function() {
			reloads++;
			return bc7(8, 8, 1);
		});
		Assert.isTrue(payload.releaseBytes());
		Assert.isFalse(payload.bytesResident);
		Assert.isNull(payload.levels[0].bytes);
		// the layout stays: sizes, lengths and the total
		Assert.equals(original.length, payload.levels[0].byteLength);
		Assert.equals(original.length + payload.levels[1].byteLength, payload.totalBytes);
		Assert.equals(8, payload.levels[0].width);

		Assert.isTrue(payload.ensureBytes());
		Assert.equals(1, reloads);
		Assert.isTrue(payload.bytesResident);
		Assert.equals(original.length, payload.levels[0].bytes.length);
		Assert.isTrue(payload.ensureBytes());
		Assert.equals(1, reloads);
	}

	public function testAReloadThatNoLongerMatchesIsRefused():Void {
		var payload = bc7(8, 8, 1);
		payload.setReloader(() -> bc7(16, 8, 1));
		Assert.isTrue(payload.releaseBytes());
		Assert.isFalse(payload.ensureBytes());
		Assert.isNull(payload.levels[0].bytes);

		payload.setReloader(() -> bc7(8, 8, 0));
		Assert.isFalse(payload.ensureBytes());

		payload.setReloader(() -> null);
		Assert.isFalse(payload.ensureBytes());

		payload.setReloader(() -> throw "gone");
		Assert.isFalse(payload.ensureBytes());

		payload.setReloader(() -> bc7(8, 8, 1));
		Assert.isTrue(payload.ensureBytes());
	}

	public function testArrayFamiliesCompareLayoutsOfReleasedMembers():Void {
		var first = texture(bc7(8, 8, 1)), second = texture(bc7(8, 8, 1)), other = texture(bc7(8, 8, 0));
		first.data.compressed.setReloader(() -> bc7(8, 8, 1));
		Assert.isTrue(first.data.compressed.releaseBytes());
		var family = new TextureArrayFamily("released");
		family.addTexture(first);
		Assert.equals(first.data.compressed.levels[0].byteLength, family.compressedLevelByteSizes[0]);
		family.addTexture(second);
		Assert.equals(2, family.layerCount);
		Assert.raises(() -> family.addTexture(other));
		family.dispose();
	}

	/** A BC7 payload of `width` x `height` with a mip chain `mips` levels deeper, each level its own size of blocks. **/
	static function bc7(width:Int, height:Int, mips:Int):CompressedTextureData {
		var levels = [];
		var w = width, h = height;
		for (i in 0...mips + 1) {
			levels.push(new CompressedTextureLevel(w, h, Bytes.alloc(Std.int(Math.max(1, Math.ceil(w / 4)) * Math.max(1, Math.ceil(h / 4)) * 16))));
			w = Std.int(Math.max(1, w >> 1));
			h = Std.int(Math.max(1, h >> 1));
		}
		return new CompressedTextureData(PackedTextureVariantFamily.BC7, 0x8E8C, width, height, levels, "pages/page.dds");
	}

	static function texture(payload:CompressedTextureData):Texture {
		var options = new TextureOptions();
		options.mipMapping = payload.levels.length > 1;
		options.premultipliedAlpha = false;
		return new Texture(new TextureData(payload.width, payload.height, null, false, null, options, payload));
	}

	/** Two BC7 mip levels, 8x8 and 4x4, with distinct block bytes. **/
	static function dds():Bytes {
		var bytes = Bytes.alloc(148 + 64 + 16);
		bytes.blit(0, Bytes.ofString("DDS "), 0, 4);
		for (field in [
			[4, 124], [12, 8], [16, 8], [28, 2], [76, 32], [84, 0x30315844], [128, 98], [132, 3], [140, 1]
		]) bytes.setInt32(field[0], field[1]);
		for (i in 148...bytes.length) bytes.set(i, i);
		return bytes;
	}
}

private class CountedDdsSource implements IAssetByteSource {
	public var readBytes:Int = 0;
	final source:BytesAssetSource;
	public var length(get, never):Int;
	function get_length():Int return source.length;
	public var streaming(get, never):Bool;
	function get_streaming():Bool return true;
	public function new(bytes:Bytes) source = new BytesAssetSource(bytes);
	public function readAt(offset:Int, destination:Bytes, destinationOffset:Int, count:Int):Void {
		readBytes += count;
		source.readAt(offset, destination, destinationOffset, count);
	}
	public function close():Void source.close();
}
