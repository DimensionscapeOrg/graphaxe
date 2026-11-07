package cases.textures;

import gx.assets.PackedTextureVariantFamily;
import gx.textures.CompressedTextureData;
import gx.textures.CompressedTextureData.CompressedTextureLevel;
import gx.textures.Texture;
import gx.textures.TextureArrayFamily;
import gx.textures.TextureData;
import gx.textures.TextureOptions;
import haxe.io.Bytes;
import utest.Assert;
import utest.Test;

class CompressedPayloadReleaseTest extends Test {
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
}
