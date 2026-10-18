package gx.rendering;

import gx.errors.ArgumentError;
import gx.textures.TextureOptions;
import gx.assets.PackedTextureVariantFamily;

/** Single-level pixel/block storage description. No source pixels or scheduling policy. */
class TextureUploadSpec
{
	public var width(default, null):Int;
	public var height(default, null):Int;
	public var byteLength(default, null):Int;
	public var premultipliedAlpha(default,null):Bool;
	public var family(default, null):PackedTextureVariantFamily;
	/** Compressed format token, following the existing CompressedTextureData contract. Zero for RGBA8. */
	public var internalFormat(default, null):Int;
	public var blockWidth(default, null):Int = 1;
	public var blockHeight(default, null):Int = 1;
	public var blockBytes(default, null):Int = 4;
	/** Bytes in one complete pixel row or compressed block row. */
	public var rowBytes(default, null):Int;
	public var rowCount(default, null):Int;
	public var isCompressed(get, never):Bool;
	private inline function get_isCompressed():Bool return family != PackedTextureVariantFamily.RAW;
	private var creationOptions:TextureOptions;
	public function new(width:Int, height:Int, ?options:TextureOptions,
			family:PackedTextureVariantFamily = PackedTextureVariantFamily.RAW, internalFormat:Int = 0)
	{
		this.family = family; this.internalFormat = internalFormat;
		switch (family)
		{
			case PackedTextureVariantFamily.RAW:
				if (internalFormat != 0) throw new ArgumentError("RGBA8 uploads do not accept a compressed format.");
			case PackedTextureVariantFamily.BC7:
				if (internalFormat != 0x8E8C && internalFormat != 0x8E8D) throw new ArgumentError("Invalid BC7 upload format.");
				blockWidth = blockHeight = 4; blockBytes = 16;
			case PackedTextureVariantFamily.ASTC:
				var index = internalFormat >= 0x93D0 ? internalFormat - 0x93D0 : internalFormat - 0x93B0;
				if (index < 0 || index > 13) throw new ArgumentError("Invalid ASTC LDR upload format.");
				var sizes = [4,4, 5,4, 5,5, 6,5, 6,6, 8,5, 8,6, 8,8, 10,5, 10,6, 10,8, 10,10, 12,10, 12,12];
				blockWidth = sizes[index * 2]; blockHeight = sizes[index * 2 + 1]; blockBytes = 16;
			case _: throw new ArgumentError("Unsupported upload storage family.");
		}
		var stride = Math.ceil(width / blockWidth) * 1.0 * blockBytes;
		var rows = Math.ceil(height / blockHeight);
		var bytes = stride * rows;
		if (width <= 0 || height <= 0 || bytes > 2147483647.0)
			throw new ArgumentError("Invalid texture upload dimensions.");
		creationOptions = options != null ? options.clone() : new TextureOptions();
		premultipliedAlpha=creationOptions.premultipliedAlpha;
		if (!Math.isFinite(creationOptions.scale)) throw new ArgumentError("Upload scale must be finite.");
		if (creationOptions.mipMapping || creationOptions.repeat || creationOptions.forcePotTexture || creationOptions.optimizeForRenderToTexture)
			throw new ArgumentError("Strip uploads require single-level, clamped, non-render-target storage.");
		this.width = width; this.height = height; byteLength = Std.int(bytes);
		rowBytes = Std.int(stride); rowCount = Std.int(rows);
	}
	/** Independent copy; modifying it cannot change an in-flight session. */
	public function options():TextureOptions return creationOptions.clone();
}
