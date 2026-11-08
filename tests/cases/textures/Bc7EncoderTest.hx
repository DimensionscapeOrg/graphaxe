package cases.textures;

import gx.assets.PackedTextureVariantFamily;
import gx.textures.Bc7Encoder;
import gx.textures.Bc7Quality;
import gx.textures.CompressedTextureParser;
import haxe.io.Bytes;
import utest.Assert;
import utest.Test;

/**
	Bc7Encoder against a decoder of the three modes it writes (1, 5 and 6). The bit layout was checked against
	Compressonator's and Pillow's decoders, which read its files identically; these tests keep it so.
**/
class Bc7EncoderTest extends Test
{
	public function testDdsIsWhatTheAssetManagerLoads():Void
	{
		var dds = Bc7Encoder.encodeDds(gradient(53, 37, false), 53, 37);
		Assert.equals(Bc7Encoder.DDS_HEADER_BYTES + 14 * 10 * 16, dds.length);
		Assert.equals(98, dds.getInt32(128), "BC7_UNORM, as the build pipeline writes");
		var parsed = CompressedTextureParser.parse(dds, "page.dds");
		Assert.equals(PackedTextureVariantFamily.BC7, parsed.family);
		Assert.equals(53, parsed.width);
		Assert.equals(37, parsed.height);
		Assert.equals(1, parsed.levels.length);
	}

	public function testGradientsSurviveInEveryMode():Void
	{
		for (quality in [Bc7Quality.FAST, Bc7Quality.BALANCED])
		{
			var opaque = gradient(64, 32, false), faded = gradient(64, 32, true);
			var solid = psnr(opaque, decode(Bc7Encoder.encodeDds(opaque, 64, 32, quality)), false);
			var fading = psnr(faded, decode(Bc7Encoder.encodeDds(faded, 64, 32, quality)), true);
			// Colour varies in two directions: each block is a plane, which mode 6's one line fits less well than mode 1
			var floor = quality == Bc7Quality.FAST ? 36 : 40;
			Assert.isTrue(solid > floor, 'an opaque gradient: $solid dB');
			Assert.isTrue(fading > floor, 'a gradient fading out: $fading dB');
		}
	}

	public function testTransparentBlocksAreClear():Void
	{
		var rgba = Bytes.alloc(8 * 8 * 4);
		var decoded = decode(Bc7Encoder.encodeDds(rgba, 8, 8));
		for (i in 0...decoded.length) Assert.equals(0, decoded.get(i));
	}

	public function testEveryTwoSubsetPartitionDecodes():Void
	{
		// One block per partition: two short ramps far apart, laid out as that partition
		var masks = [
			0xCCCC, 0x8888, 0xEEEE, 0xECC8, 0xC880, 0xFEEC, 0xFEC8, 0xEC80, 0xC800, 0xFFEC, 0xFE80, 0xE800, 0xFFE8, 0xFF00, 0xFFF0, 0xF000,
			0xF710, 0x008E, 0x7100, 0x08CE, 0x008C, 0x7310, 0x3100, 0x8CCE, 0x088C, 0x3110, 0x6666, 0x366C, 0x17E8, 0x0FF0, 0x718E, 0x399C,
			0xAAAA, 0xF0F0, 0x5A5A, 0x33CC, 0x3C3C, 0x55AA, 0x9696, 0xA55A, 0x73CE, 0x13C8, 0x324C, 0x3BDC, 0x6996, 0xC33C, 0x9966, 0x0660,
			0x0272, 0x04E4, 0x4E40, 0x2720, 0xC936, 0x936C, 0x39C6, 0x639C, 0x9336, 0x9CC6, 0x817E, 0xE718, 0xCCF0, 0x0FCC, 0x7744, 0xEE22
		];
		var width = 256, rgba = Bytes.alloc(width * 4 * 4);
		for (b in 0...64)
		{
			var mask = masks[b], second = 0, first = 0;
			var seconds = 0;
			for (i in 0...16) if ((mask >> i) & 1 != 0) seconds++;
			for (i in 0...16)
			{
				var inSecond = (mask >> i) & 1 != 0;
				var t = inSecond ? second++ / Math.max(1, seconds - 1) : first++ / Math.max(1, 16 - seconds - 1);
				var from = inSecond ? [20, 60, 210] : [200, 30, 40], to = inSecond ? [60, 200, 230] : [230, 80, 20];
				var at = ((i >> 2) * width + b * 4 + (i & 3)) * 4;
				for (c in 0...3) rgba.set(at + c, Math.round(from[c] + (to[c] - from[c]) * t));
				rgba.set(at + 3, 255);
			}
		}
		var dds = Bc7Encoder.encodeDds(rgba, width, 4, Bc7Quality.BALANCED);
		var decoded = decode(dds), worst = 0, mode1 = 0;
		for (i in 0...rgba.length) worst = Std.int(Math.max(worst, Math.abs(rgba.get(i) - decoded.get(i))));
		for (b in 0...64) if (dds.get(Bc7Encoder.DDS_HEADER_BYTES + b * 16) & 3 == 2) mode1++;
		Assert.equals(64, mode1, "every block in two subsets");
		Assert.isTrue(worst <= 12, "within 12 levels: " + worst);
	}

	public function testSoftEdgesUseSeparateAlpha():Void
	{
		// A sprite's antialiased edge: colour detail across, alpha fading down
		var rgba = Bytes.alloc(16 * 16 * 4);
		for (y in 0...16) for (x in 0...16)
		{
			var at = (y * 16 + x) * 4;
			rgba.set(at, (x * 37) & 255);
			rgba.set(at + 1, 128);
			rgba.set(at + 2, (255 - x * 23) & 255);
			rgba.set(at + 3, Std.int(255 * (y & 3) / 3));
		}
		var fast = psnr(rgba, decode(Bc7Encoder.encodeDds(rgba, 16, 16, Bc7Quality.FAST)), true);
		var balanced = psnr(rgba, decode(Bc7Encoder.encodeDds(rgba, 16, 16, Bc7Quality.BALANCED)), true);
		Assert.isTrue(balanced > fast + 3, 'balanced $balanced dB over fast $fast dB');
	}

	static function gradient(width:Int, height:Int, fade:Bool):Bytes
	{
		var rgba = Bytes.alloc(width * height * 4);
		for (y in 0...height) for (x in 0...width)
		{
			var at = (y * width + x) * 4;
			rgba.set(at, Std.int(x * 255 / (width - 1)));
			rgba.set(at + 1, Std.int(y * 255 / (height - 1)));
			rgba.set(at + 2, 255 - Std.int(x * 255 / (width - 1)));
			rgba.set(at + 3, fade ? Std.int(x * 255 / (width - 1)) : 255);
		}
		return rgba;
	}

	/** PSNR in dB; `seen` counts colour by alpha, as a shader shows it. */
	static function psnr(source:Bytes, decoded:Bytes, seen:Bool):Float
	{
		var total = 0.0;
		var pixels = Std.int(source.length / 4);
		for (i in 0...pixels)
		{
			var weight = seen ? source.get(i * 4 + 3) / 255 : 1.0;
			for (c in 0...4)
			{
				var d = (source.get(i * 4 + c) - decoded.get(i * 4 + c)) * (c == 3 ? 1.0 : weight);
				total += d * d;
			}
		}
		var mse = total / (pixels * 4);
		return mse == 0 ? 100 : 10 * Math.log(255 * 255 / mse) / Math.log(10);
	}

	/** RGBA of a DDS's BC7 blocks, for the modes the encoder writes. */
	static function decode(dds:Bytes):Bytes
	{
		var height = dds.getInt32(12), width = dds.getInt32(16);
		var out = Bytes.alloc(width * height * 4);
		var blocksWide = (width + 3) >> 2;
		for (by in 0...(height + 3) >> 2) for (bx in 0...blocksWide)
		{
			var texels = decodeBlock(dds, Bc7Encoder.DDS_HEADER_BYTES + (by * blocksWide + bx) * 16);
			for (i in 0...16)
			{
				var x = bx * 4 + (i & 3), y = by * 4 + (i >> 2);
				if (x >= width || y >= height) continue;
				for (c in 0...4) out.set((y * width + x) * 4 + c, texels[i * 4 + c]);
			}
		}
		return out;
	}

	static function decodeBlock(data:Bytes, offset:Int):Array<Int>
	{
		var position = 0;
		function bits(count:Int):Int
		{
			var value = 0;
			for (i in 0...count)
			{
				var at = position + i;
				value |= ((data.get(offset + (at >> 3)) >> (at & 7)) & 1) << i;
			}
			position += count;
			return value;
		}
		var mode = 0;
		while (mode < 8 && bits(1) == 0) mode++;
		var texels = [for (_ in 0...64) 0];
		function lerp(e0:Int, e1:Int, weight:Int):Int
			return ((64 - weight) * e0 + weight * e1 + 32) >> 6;
		var w2 = [0, 21, 43, 64], w3 = [0, 9, 18, 27, 37, 46, 55, 64], w4 = [0, 4, 9, 13, 17, 21, 26, 30, 34, 38, 43, 47, 51, 55, 60, 64];
		switch mode
		{
			case 6:
				var e = [for (_ in 0...8) bits(7)];
				var p0 = bits(1), p1 = bits(1);
				for (i in 0...16)
				{
					var index = bits(i == 0 ? 3 : 4);
					for (c in 0...4) texels[i * 4 + c] = lerp((e[c * 2] << 1) | p0, (e[c * 2 + 1] << 1) | p1, w4[index]);
				}
			case 5:
				bits(2);
				var colour = [for (_ in 0...6) bits(7)];
				var a0 = bits(8), a1 = bits(8);
				for (i in 0...16)
				{
					var index = bits(i == 0 ? 1 : 2);
					for (c in 0...3)
					{
						var e0 = colour[c * 2], e1 = colour[c * 2 + 1];
						texels[i * 4 + c] = lerp((e0 << 1) | (e0 >> 6), (e1 << 1) | (e1 >> 6), w2[index]);
					}
				}
				for (i in 0...16) texels[i * 4 + 3] = lerp(a0, a1, w2[bits(i == 0 ? 1 : 2)]);
			case 1:
				var masks = [
					0xCCCC, 0x8888, 0xEEEE, 0xECC8, 0xC880, 0xFEEC, 0xFEC8, 0xEC80, 0xC800, 0xFFEC, 0xFE80, 0xE800, 0xFFE8, 0xFF00, 0xFFF0, 0xF000,
					0xF710, 0x008E, 0x7100, 0x08CE, 0x008C, 0x7310, 0x3100, 0x8CCE, 0x088C, 0x3110, 0x6666, 0x366C, 0x17E8, 0x0FF0, 0x718E, 0x399C,
					0xAAAA, 0xF0F0, 0x5A5A, 0x33CC, 0x3C3C, 0x55AA, 0x9696, 0xA55A, 0x73CE, 0x13C8, 0x324C, 0x3BDC, 0x6996, 0xC33C, 0x9966, 0x0660,
					0x0272, 0x04E4, 0x4E40, 0x2720, 0xC936, 0x936C, 0x39C6, 0x639C, 0x9336, 0x9CC6, 0x817E, 0xE718, 0xCCF0, 0x0FCC, 0x7744, 0xEE22
				];
				var anchors = [
					15, 15, 15, 15, 15, 15, 15, 15, 15, 15, 15, 15, 15, 15, 15, 15, 15, 2, 8, 2, 2, 8, 8, 15, 2, 8, 2, 2, 8, 8, 2, 2,
					15, 15, 6, 8, 2, 8, 15, 15, 2, 8, 2, 2, 2, 15, 15, 6, 6, 2, 6, 8, 15, 15, 2, 2, 15, 15, 15, 15, 15, 2, 2, 15
				];
				var partition = bits(6);
				var e = [for (_ in 0...12) bits(6)];
				var p = [bits(1), bits(1)];
				for (i in 0...16)
				{
					var subset = (masks[partition] >> i) & 1;
					var index = bits(i == 0 || i == anchors[partition] ? 2 : 3);
					for (c in 0...3)
					{
						var v0 = (e[c * 4 + subset * 2] << 1) | p[subset], v1 = (e[c * 4 + subset * 2 + 1] << 1) | p[subset];
						texels[i * 4 + c] = lerp((v0 << 1) | (v0 >> 6), (v1 << 1) | (v1 >> 6), w3[index]);
					}
					texels[i * 4 + 3] = 255;
				}
			default:
				throw 'mode $mode is not written by the encoder';
		}
		return texels;
	}
}
