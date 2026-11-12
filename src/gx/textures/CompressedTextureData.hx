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
	/** Whether every level's encoded bytes are held in memory (see `releaseBytes`). */
	public var bytesResident(get, never):Bool;
	/** Whether `releaseBytes` can drop the encoded bytes, because a reloader can read them again. */
	public var reloadable(get, never):Bool;
	/**
	 * Drop the encoded bytes once the payload is on the GPU (when it is `reloadable`): render contexts reload them
	 * through the reloader when they need them again, after a context loss for example.
	 */
	public var releaseAfterUpload:Bool = false;

	private var reloader:Void->Null<CompressedTextureData>;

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
			if (level == null) continue;
			totalBytes += level.byteLength;
		}
	}

	/**
	 * Sets how the encoded bytes are read again after `releaseBytes`: `reloader` returns a fresh parse of the same
	 * source, or `null` when it cannot. It must return synchronously.
	 */
	public function setReloader(reloader:Void->Null<CompressedTextureData>):Void
	{
		this.reloader = reloader;
	}

	/**
	 * Drops every level's encoded bytes, keeping the format, sizes and byte lengths. Only a `reloadable` payload can
	 * release them: `ensureBytes` reads them again.
	 *
	 * @return `true` if the bytes were released.
	 */
	public function releaseBytes():Bool
	{
		if (reloader == null) return false;
		for (level in levels) if (level != null) level.__setBytes(null);
		return true;
	}

	/**
	 * Makes sure every level's encoded bytes are in memory, reloading them after `releaseBytes`.
	 *
	 * @return `false` if they were released and could not be read again, or the source no longer matches.
	 */
	public function ensureBytes():Bool
	{
		if (get_bytesResident()) return true;
		if (reloader == null) return false;
		var fresh = try reloader() catch (_:Dynamic) null;
		if (fresh == null || fresh.family != family || fresh.internalFormat != internalFormat || fresh.width != width || fresh.height != height
			|| fresh.levels.length != levels.length) return false;
		for (i in 0...levels.length)
		{
			var level = levels[i], source = fresh.levels[i];
			if (level == null) continue;
			if (source == null || source.bytes == null || source.bytes.length != level.byteLength) return false;
		}
		for (i in 0...levels.length) if (levels[i] != null) levels[i].__setBytes(fresh.levels[i].bytes);
		return true;
	}

	function get_bytesResident():Bool
	{
		for (level in levels) if (level != null && level.bytes == null && level.byteLength > 0) return false;
		return true;
	}

	inline function get_reloadable():Bool
	{
		return reloader != null;
	}
}

/**
 * Single mip level inside a compressed texture payload.
 */
class CompressedTextureLevel
{
	/** Encoded level bytes, or `null` while the payload has released them. */
	public var bytes(default, null):Bytes;
	/** Length of the encoded bytes, held or released. */
	public var byteLength(default, null):Int;
	/** Native height in pixels. */
	public var height(default, null):Int;
	/** Native width in pixels. */
	public var width(default, null):Int;

	/**
	 * Creates a compressed texture level.
	 *
	 * @param width Native width in pixels.
	 * @param height Native height in pixels.
	 * @param bytes Encoded level bytes, or null for a level not read yet (its payload reads it through its reloader).
	 * @param byteLength The encoded length when `bytes` is null.
	 */
	public function new(width:Int, height:Int, bytes:Bytes, byteLength:Int = 0)
	{
		this.width = width;
		this.height = height;
		this.bytes = bytes;
		this.byteLength = bytes != null ? bytes.length : byteLength;
	}

	@:allow(gx.textures.CompressedTextureData)
	private function __setBytes(value:Bytes):Void
	{
		bytes = value;
	}
}
