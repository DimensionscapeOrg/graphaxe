package gx.textures;

/** Independent sampled backing with borrowed CPU pixels/blocks or a bounded reload recipe, not source ownership.
 * Keeps producer membership and wrappers intact. Refresh/publish outside rendering;
 * consumers must decline stale placement until refresh completes. Never write replica pixels.
 */
class TextureReplica {
	public var source(default, null):TextureData;
	public var texture(default, null):Texture;
	public var revision(default, null):Int;
	/** Borrowed buffer identities retained for recovery/diagnostics; never modify these buffers. */
	public var snapshot(default,null):TexturePayloadSnapshot;
	public function matchesSource():Bool return snapshot.matches();
	/** Raw union-region bytes awaiting refresh; missing history conservatively means a full layer. */
	public var pendingBytes(get,never):Int;
	private function get_pendingBytes():Int {
		if (source.isCompressed() || source.uploadOnly) return snapshot.matches() ? 0 : snapshot.byteLength;
		if(source.contentRevision==revision)return 0;
		var dirty=source.__dirtyPixelsSince(revision);
		return dirty!=null ? Std.int(dirty.width*dirty.height*4) : source.width*source.height*4;
	}
	public function new(source:TextureData) {
		snapshot=new TexturePayloadSnapshot(source);
		this.source=source;
		var options=source.options!=null ? source.options.clone() : new TextureOptions();
		options.premultipliedAlpha=source.premultipliedAlpha;
		texture=source.isCompressed() || source.uploadOnly ? new Texture(new TextureData(source.width,source.height,null,source.premultipliedAlpha,null,options,source.compressed))
			: Texture.fromPixels(source.width,source.height,source.pixels,options);
		if(source.uploadOnly){texture.data.uploadOnly=true;texture.data.uploadSpec=source.uploadSpec;texture.data.rowSource=source.rowSource;}
		if(source.isCompressed())texture.data.borrowedPayload=snapshot;
		texture.data.automaticBatching=false;
		revision=source.contentRevision;
	}
	/** Refreshes the GPU revision even if the CPU buffer was updated in place. */
	public function refresh():Void {
		if (source.isCompressed() || source.uploadOnly) throw new gx.errors.StateError("Compressed/source-backed replicas require complete staged replacement, not CPU regional refresh.");
		if (texture==null || texture.data.disposed || !TexturePayloadSnapshot.canBorrow(source)
			|| source.width!=texture.data.width || source.height!=texture.data.height || source.premultipliedAlpha!=texture.data.premultipliedAlpha)
			throw new gx.errors.StateError("TextureReplica source changed compatibility or was disposed.");
		if (revision==source.contentRevision) return;
		var dirty=source.__dirtyPixelsSince(revision);
		texture.data.pixels=source.pixels;
		// Mirror the source's journal without exporting/copying pixels. Missing history is a
		// full-layer patch, not an array reallocation: compatibility/membership did not change.
		texture.data.__markContentUpdated(dirty!=null ? dirty : new gx.math.Rectangle(0,0,source.width,source.height));
		revision=source.contentRevision;
		snapshot.refreshRaw();
	}
	/** Releases only the replica; source storage and family remain producer-owned. */
	public function dispose():Void { if(texture!=null)texture.dispose(); texture=null; }
}
