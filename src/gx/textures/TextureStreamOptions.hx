package gx.textures;

import gx.errors.ArgumentError;

/**
 * Construction options for {@link TextureStream}.
 *
 * Texture streams are true residency managers rather than atlas packers. They keep a stable
 * published texture handle per logical id while loading, upgrading, and evicting full texture
 * levels over time.
 */
class TextureStreamOptions
{
	/** Prefer source-backed RGBA8 KTX2 strip uploads when runtime/source/backend support them. */
	public var chunkedUploads:Bool = true;
	/** Opt-in native PNG row decode. Off until decoder-backed batching recipes are supported.
	 * Unsupported PNG features/options/providers use the ordinary image loader with a fallback reason.
	 */
	public var pngRowUploads:Bool = false;
	/** Optional explicit shared owner. Caller advances/disposes it; otherwise the supplied runtime owns one. */
	public var uploadQueue:TextureUploadQueue;
	/** Default texture creation options applied to file-backed and snapshot-backed levels. */
	public var defaultTextureOptions:TextureOptions;
	/** Maximum number of resident entries the stream should keep before evicting LRU entries. */
	public var maxResidentEntries:Int;
	/** Maximum estimated resident bytes the stream should keep before evicting LRU entries. */
	public var maxResidentBytes:Int;
	/** Residency-control mode used after requests, releases, and completed loads. */
	public var mode:TextureStreamMode;
	/** Whether the stream should load coarser levels before finer levels when multiple levels exist. */
	public var progressiveLoading:Bool;

	/**
	 * Creates a new texture-stream options bag.
	 *
	 * @param maxResidentEntries Maximum resident entry count. Use `0` for no entry-count limit.
	 * @param maxResidentBytes Maximum resident byte estimate. Use `0` for no byte-budget limit.
	 * @param mode Residency-control mode.
	 * @param progressiveLoading Whether coarser levels should load before finer levels.
	 * @param defaultTextureOptions Default texture creation options for raw file-backed levels.
	 */
	public function new(maxResidentEntries:Int = 0, maxResidentBytes:Int = 0, mode:TextureStreamMode = AUTOMATIC, progressiveLoading:Bool = true,
			?defaultTextureOptions:TextureOptions)
	{
		if (maxResidentEntries < 0) throw new ArgumentError("TextureStreamOptions maxResidentEntries must be zero or greater.");
		if (maxResidentBytes < 0) throw new ArgumentError("TextureStreamOptions maxResidentBytes must be zero or greater.");
		this.maxResidentEntries = maxResidentEntries;
		this.maxResidentBytes = maxResidentBytes;
		this.mode = mode != null ? mode : TextureStreamMode.AUTOMATIC;
		this.progressiveLoading = progressiveLoading;
		this.defaultTextureOptions = defaultTextureOptions != null ? defaultTextureOptions.clone() : new TextureOptions();
	}

	/** @return Deep copy of this options bag. */
	public function clone():TextureStreamOptions
	{
		var result = new TextureStreamOptions(maxResidentEntries, maxResidentBytes, mode, progressiveLoading,
			defaultTextureOptions != null ? defaultTextureOptions.clone() : null);
		result.chunkedUploads = chunkedUploads; result.pngRowUploads = pngRowUploads;
		result.uploadQueue = uploadQueue; return result;
	}
}
