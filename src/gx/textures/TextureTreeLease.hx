package gx.textures;

/** Pins an entry's placement and page payload until released. Does not own the texture. */
class TextureTreeLease {
	public var entry(default, null):TextureTreeEntry;
	public var released(default, null):Bool = false;
	public var texture(get, never):Texture;

	@:allow(gx.textures.TextureTree)
	private function new(entry:TextureTreeEntry) {
		this.entry = entry;
	}

	private function get_texture():Texture {
		return !released && entry != null ? entry.texture : null;
	}

	/** Idempotent. Release before clearing or disposing the owning tree. */
	public function release():Void {
		if (released) return;
		released = true;
		if (entry != null) entry.__release();
		entry = null;
	}
}
