package gx.textures;

import haxe.io.Bytes;
import gx.assets.PackedTextureVariantFamily;
import gx.errors.AssetError;
import gx.textures.CompressedTextureData.CompressedTextureLevel;

@:dox(hide)
class CompressedTextureParser
{
	private static inline final DDS_BC7_UNORM:Int = 98;
	private static inline final DDS_BC7_SRGB:Int = 99;
	private static inline final DDS_DXT10_FOURCC:Int = 0x30315844;
	private static inline final GL_COMPRESSED_RGBA_BPTC_UNORM:Int = 0x8E8C;
	private static inline final GL_COMPRESSED_SRGB_ALPHA_BPTC_UNORM:Int = 0x8E8D;
	private static inline final KTX_ENDIAN_LE:Int = 0x04030201;

	/**
	 * Parses compressed texture bytes into structured ASTC or BC7 payload metadata.
	 *
	 * This helper backs the public texture loading API and is intentionally hidden from generated
	 * docs until the low-level parser contract is stabilized.
	 */
	public static function parse(bytes:Bytes, ?sourcePath:String, family:PackedTextureVariantFamily = null):CompressedTextureData
	{
		if (bytes == null || bytes.length == 0)
		{
			throw new AssetError("Compressed texture bytes must not be empty.");
		}

		if (isKtx2(bytes)) return parseKtx2(bytes, sourcePath);
		var resolvedFamily = family != null ? family : inferFamily(sourcePath, bytes);
		return switch (resolvedFamily)
		{
			case PackedTextureVariantFamily.ASTC:
				parseKtx(bytes, sourcePath);
			case PackedTextureVariantFamily.BC7:
				parseDds(bytes, sourcePath);
			case PackedTextureVariantFamily.RAW:
				throw new AssetError("RAW texture variants are not compressed texture payloads.");
			case _:
				throw new AssetError("Unsupported compressed texture family `" + resolvedFamily + "`" + describeSource(sourcePath) + ".");
		};
	}

	private static function parseDds(bytes:Bytes, sourcePath:String):CompressedTextureData
	{
		return parseDdsLayout(bytes, bytes.length, sourcePath, (offset, size) -> bytes.sub(offset, size));
	}

	/**
	 * Parses a DDS BC7 payload from a byte source without holding the whole file: the 148-byte header, then each mip
	 * level read straight into its own buffer, so a load never has the file and its levels in memory together.
	 */
	public static function parseDdsSource(source:gx.assets.IAssetByteSource, ?sourcePath:String):CompressedTextureData
	{
		if (source.length < 148) throw new AssetError("DDS texture is truncated" + describeSource(sourcePath) + ".");
		var header = Bytes.alloc(148);
		source.readAt(0, header, 0, 148);
		return parseDdsLayout(header, source.length, sourcePath, function(offset, size)
		{
			var level = Bytes.alloc(size);
			source.readAt(offset, level, 0, size);
			return level;
		});
	}

	/**
	 * Parses only a DDS BC7 payload's header from a byte source: the format and every mip level's size, with no level
	 * read. Set a reloader before uploading it (`AssetManager.deferCompressedTextureBytes`): the levels are read then.
	 */
	public static function parseDdsHeader(source:gx.assets.IAssetByteSource, ?sourcePath:String):CompressedTextureData
	{
		if (source.length < 148) throw new AssetError("DDS texture is truncated" + describeSource(sourcePath) + ".");
		var header = Bytes.alloc(148);
		source.readAt(0, header, 0, 148);
		return parseDdsLayout(header, source.length, sourcePath, (_, _) -> null);
	}

	/**
	 * The DDS header in `bytes` (at least its first 148), levels read from a payload `length` bytes long; a level
	 * `readLevel` gives null for is left unread, with its size.
	 */
	private static function parseDdsLayout(bytes:Bytes, length:Int, sourcePath:String, readLevel:(Int, Int) -> Bytes):CompressedTextureData
	{
		if (length < 148) throw new AssetError("DDS texture is truncated" + describeSource(sourcePath) + ".");
		if (readAscii(bytes, 0, 4) != "DDS ") throw new AssetError("Invalid DDS header" + describeSource(sourcePath) + ".");
		if (readInt32LE(bytes, 4) != 124) throw new AssetError("Unsupported DDS header size" + describeSource(sourcePath) + ".");

		var height = readInt32LE(bytes, 12);
		var width = readInt32LE(bytes, 16);
		var mipLevelCount = readInt32LE(bytes, 28);
		if (mipLevelCount <= 0) mipLevelCount = 1;

		var pixelFormatSize = readInt32LE(bytes, 76);
		if (pixelFormatSize != 32) throw new AssetError("Unsupported DDS pixel format header" + describeSource(sourcePath) + ".");
		var fourCC = readInt32LE(bytes, 84);
		if (fourCC != DDS_DXT10_FOURCC)
		{
			throw new AssetError("Only DDS DX10 BC7 payloads are supported" + describeSource(sourcePath) + ".");
		}

		var dxgiFormat = readInt32LE(bytes, 128);
		var internalFormat = switch (dxgiFormat)
		{
			case DDS_BC7_UNORM: GL_COMPRESSED_RGBA_BPTC_UNORM;
			case DDS_BC7_SRGB: GL_COMPRESSED_SRGB_ALPHA_BPTC_UNORM;
			default:
				throw new AssetError("Unsupported DDS DXGI format `" + dxgiFormat + "`" + describeSource(sourcePath) + ".");
		};

		var resourceDimension = readInt32LE(bytes, 132);
		var arraySize = readInt32LE(bytes, 140);
		if (resourceDimension != 3 || arraySize != 1)
		{
			throw new AssetError("Only 2D DDS textures are supported" + describeSource(sourcePath) + ".");
		}

		var offset = 148;
		var levelWidth = width;
		var levelHeight = height;
		var levels:Array<CompressedTextureLevel> = [];
		for (_ in 0...mipLevelCount)
		{
			var blockWidth = Std.int(Math.ceil(levelWidth / 4.0));
			var blockHeight = Std.int(Math.ceil(levelHeight / 4.0));
			var levelSize = blockWidth * blockHeight * 16;
			if (offset + levelSize > length)
			{
				throw new AssetError("DDS mip level data is truncated" + describeSource(sourcePath) + ".");
			}

			levels.push(new CompressedTextureLevel(levelWidth, levelHeight, readLevel(offset, levelSize), levelSize));
			offset += levelSize;
			levelWidth = levelWidth > 1 ? levelWidth >> 1 : 1;
			levelHeight = levelHeight > 1 ? levelHeight >> 1 : 1;
		}

		return new CompressedTextureData(PackedTextureVariantFamily.BC7, internalFormat, width, height, levels, sourcePath);
	}

	private static function parseKtx(bytes:Bytes, sourcePath:String):CompressedTextureData
	{
		if (bytes.length < 64) throw new AssetError("KTX texture is truncated" + describeSource(sourcePath) + ".");
		var identifier = [0xAB, 0x4B, 0x54, 0x58, 0x20, 0x31, 0x31, 0xBB, 0x0D, 0x0A, 0x1A, 0x0A];
		for (index in 0...identifier.length)
		{
			if (bytes.get(index) != identifier[index]) throw new AssetError("Invalid KTX header" + describeSource(sourcePath) + ".");
		}

		if (readInt32LE(bytes, 12) != KTX_ENDIAN_LE)
		{
			throw new AssetError("Only little-endian KTX textures are supported" + describeSource(sourcePath) + ".");
		}

		var glType = readInt32LE(bytes, 16);
		var glFormat = readInt32LE(bytes, 24);
		var glInternalFormat = readInt32LE(bytes, 28);
		var width = readInt32LE(bytes, 36);
		var height = readInt32LE(bytes, 40);
		var depth = readInt32LE(bytes, 44);
		var arrayElements = readInt32LE(bytes, 48);
		var faceCount = readInt32LE(bytes, 52);
		var mipLevelCount = readInt32LE(bytes, 56);
		if (mipLevelCount <= 0) mipLevelCount = 1;
		var keyValueBytes = readInt32LE(bytes, 60);

		if (glType != 0 || glFormat != 0)
		{
			throw new AssetError("Only compressed KTX textures are supported" + describeSource(sourcePath) + ".");
		}
		if (depth > 1 || arrayElements > 0 || faceCount != 1)
		{
			throw new AssetError("Only 2D single-face KTX textures are supported" + describeSource(sourcePath) + ".");
		}
		if (!isAstcInternalFormat(glInternalFormat))
		{
			throw new AssetError("Unsupported KTX compressed format `" + glInternalFormat + "`" + describeSource(sourcePath) + ".");
		}

		var offset = 64 + keyValueBytes;
		var levelWidth = width;
		var levelHeight = height;
		var levels:Array<CompressedTextureLevel> = [];
		for (_ in 0...mipLevelCount)
		{
			if (offset + 4 > bytes.length)
			{
				throw new AssetError("KTX mip header is truncated" + describeSource(sourcePath) + ".");
			}

			var imageSize = readInt32LE(bytes, offset);
			offset += 4;
			if (offset + imageSize > bytes.length)
			{
				throw new AssetError("KTX mip level data is truncated" + describeSource(sourcePath) + ".");
			}

			levels.push(new CompressedTextureLevel(levelWidth, levelHeight, bytes.sub(offset, imageSize)));
			offset += imageSize;
			while ((offset & 3) != 0) offset++;
			levelWidth = levelWidth > 1 ? levelWidth >> 1 : 1;
			levelHeight = levelHeight > 1 ? levelHeight >> 1 : 1;
		}

		return new CompressedTextureData(PackedTextureVariantFamily.ASTC, glInternalFormat, width, height, levels, sourcePath);
	}

	/** KTX2, plain or supercompressed, through `Ktx2Reader`: every level, inflated. */
	private static function parseKtx2(bytes:Bytes, sourcePath:String):CompressedTextureData
	{
		var source = new gx.assets.BytesAssetSource(bytes);
		try
		{
			var reader = new Ktx2Reader(source);
			if (reader.family == PackedTextureVariantFamily.RAW)
				throw new AssetError("RGBA8 KTX2 is not a compressed texture payload" + describeSource(sourcePath) + ".");
			var levels = [for (i in 0...reader.levelCount) new CompressedTextureLevel(reader.level(i).width, reader.level(i).height, reader.readLevel(i))];
			source.close();
			return new CompressedTextureData(reader.family, reader.internalFormat, reader.width, reader.height, levels, sourcePath);
		}
		catch (error:Dynamic)
		{
			source.close();
			throw error;
		}
	}

	private static function isKtx2(bytes:Bytes):Bool
	{
		var identifier = [0xAB, 0x4B, 0x54, 0x58, 0x20, 0x32, 0x30, 0xBB, 0x0D, 0x0A, 0x1A, 0x0A];
		if (bytes.length < identifier.length) return false;
		for (index in 0...identifier.length) if (bytes.get(index) != identifier[index]) return false;
		return true;
	}

	private static function inferFamily(sourcePath:String, bytes:Bytes):PackedTextureVariantFamily
	{
		var extension = sourcePath != null ? haxe.io.Path.extension(sourcePath).toLowerCase() : "";
		return switch (extension)
		{
			case "ktx": PackedTextureVariantFamily.ASTC;
			case "dds": PackedTextureVariantFamily.BC7;
			default:
				if (bytes.length >= 12 && readAscii(bytes, 0, 4) == "DDS ") PackedTextureVariantFamily.BC7;
				else if (bytes.length >= 12 && bytes.get(1) == 0x4B && bytes.get(2) == 0x54 && bytes.get(3) == 0x58) PackedTextureVariantFamily.ASTC;
				else throw new AssetError("Could not infer compressed texture family" + describeSource(sourcePath) + ".");
		};
	}

	private static function isAstcInternalFormat(value:Int):Bool
	{
		return (value >= 0x93B0 && value <= 0x93BD) || (value >= 0x93D0 && value <= 0x93DD);
	}

	private static function readAscii(bytes:Bytes, offset:Int, length:Int):String
	{
		return bytes.sub(offset, length).toString();
	}

	private static inline function readInt32LE(bytes:Bytes, offset:Int):Int
	{
		return bytes.get(offset)
			| (bytes.get(offset + 1) << 8)
			| (bytes.get(offset + 2) << 16)
			| (bytes.get(offset + 3) << 24);
	}

	private static function describeSource(sourcePath:String):String
	{
		return sourcePath != null && sourcePath.length > 0 ? " for `" + sourcePath + "`" : "";
	}
}
