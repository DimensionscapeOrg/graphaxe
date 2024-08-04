package gx.textures;

/** Independent sampled backing with borrowed CPU pixels, not source ownership.
 * Keeps producer membership and wrappers intact. Refresh/publish outside rendering;
 * consumers must decline stale placement until refresh completes. Never write replica pixels.
 */
class TextureReplica {
	public var source(default, null):TextureData;
	public var texture(default, null):Texture;
	public var revision(default, null):Int;
	/** Raw union-region bytes awaiting refresh; missing history conservatively means a full layer. */
	public var pendingBytes(get,never):Int;
	private function get_pendingBytes():Int {
		if(source.contentRevision==revision)return 0;
		var dirty=source.__dirtyPixelsSince(revision);
		return dirty!=null ? Std.int(dirty.width*dirty.height*4) : source.width*source.height*4;
	}
	public function new(source:TextureData) {
		if (!canBorrow(source)) throw new gx.errors.ArgumentError("TextureReplica requires live CPU RGBA pixels without mipmaps/repetition.");
		this.source=source;
		var options=source.options!=null ? source.options.clone() : new TextureOptions();
		options.premultipliedAlpha=source.premultipliedAlpha;
		texture=Texture.fromPixels(source.width,source.height,source.pixels,options);
		texture.data.automaticBatching=false;
		revision=source.contentRevision;
	}
	/** Refreshes the GPU revision even if the CPU buffer was updated in place. */
	public function refresh():Void {
		if (texture==null || texture.data.disposed || !canBorrow(source)
			|| source.width!=texture.data.width || source.height!=texture.data.height || source.premultipliedAlpha!=texture.data.premultipliedAlpha)
			throw new gx.errors.StateError("TextureReplica source changed compatibility or was disposed.");
		if (revision==source.contentRevision) return;
		var dirty=source.__dirtyPixelsSince(revision);
		texture.data.pixels=source.pixels;
		// Mirror the source's journal without exporting/copying pixels. Missing history is a
		// full-layer patch, not an array reallocation: compatibility/membership did not change.
		texture.data.__markContentUpdated(dirty!=null ? dirty : new gx.math.Rectangle(0,0,source.width,source.height));
		revision=source.contentRevision;
	}
	/** Releases only the replica; source storage and family remain producer-owned. */
	public function dispose():Void { if(texture!=null)texture.dispose(); texture=null; }
	private static function canBorrow(data:TextureData):Bool return data!=null && !data.disposed && !data.isRenderTarget()
		&& !data.isCompressed() && !data.usesMipMapping() && data.width>0 && data.height>0
		&& data.pixels!=null && data.pixels.length==data.width*data.height*4
		&& (data.options==null || (!data.options.repeat && !data.options.forcePotTexture && !data.options.optimizeForRenderToTexture));
}
