package gx.textures;

import haxe.io.Bytes;
import gx.assets.PackedTextureVariantFamily;

/**
 * Parsed compressed texture payload for ASTC or BC7 assets.
 */
class CompressedTextureData
{
	/** Compression family the payload belongs to. */
	public var family(default, null):PackedTextureVariantFamily;
	/** Native height in pixels. */
	public var height(default, null):Int;
	/** GL internal format used when uploading the texture. */
	public var internalFormat(default, null):Int;
	/** Ordered mip levels from largest to smallest. */
	public var levels(default, null):Array<CompressedTextureLevel>;
	/** Optional source path used to derive or report the payload. */
	public var sourcePath(default, null):String;
	/** Total encoded byte size across all mip levels. */
	public var totalBytes(default, null):Int;
	/** Native width in pixels. */
	public var width(default, null):Int;

	/**
	 * Creates compressed texture metadata.
	 *
	 * @param family Compression family.
	 * @param internalFormat GL internal format.
	 * @param width Native width in pixels.
	 * @param height Native height in pixels.
	 * @param levels Mip levels from largest to smallest.
	 * @param sourcePath Optional source path.
	 */
	public function new(family:PackedTextureVariantFamily, internalFormat:Int, width:Int, height:Int, levels:Array<CompressedTextureLevel>, ?sourcePath:String)
	{
		this.family = family;
		this.internalFormat = internalFormat;
		this.width = width;
		this.height = height;
		this.levels = levels != null ? levels.copy() : [];
		this.sourcePath = sourcePath;
		totalBytes = 0;
		for (level in this.levels)
		{
			if (level == null || level.bytes == null) continue;
			totalBytes += level.bytes.length;
		}
	}
}

/**
 * Single mip level inside a compressed texture payload.
 */
class CompressedTextureLevel
{
	/** Encoded level bytes. */
	public var bytes(default, null):Bytes;
	/** Native height in pixels. */
	public var height(default, null):Int;
	/** Native width in pixels. */
	public var width(default, null):Int;

	/**
	 * Creates a compressed texture level.
	 *
	 * @param width Native width in pixels.
	 * @param height Native height in pixels.
	 * @param bytes Encoded level bytes.
	 */
	public function new(width:Int, height:Int, bytes:Bytes)
	{
		this.width = width;
		this.height = height;
		this.bytes = bytes;
	}
}
