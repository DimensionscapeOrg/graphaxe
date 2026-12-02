package gx.textures._internal;

import gx.math.Rectangle;

/** Where a picture lies on a page of a `DynamicTextureAtlas`, in pixels and without its padding, and the names it has. **/
class DynamicTextureAtlasPlace {
	public final x:Int;
	public final y:Int;
	public final width:Int;
	public final height:Int;
	public final names:Array<String> = [];
	/** What it was copied from, if that can be added again without taking any more room. **/
	public var source:DynamicTextureAtlasSource;

	public function new(region:Rectangle) {
		x = Std.int(region.x);
		y = Std.int(region.y);
		width = Std.int(region.width);
		height = Std.int(region.height);
	}

	/** Whether it is the one to pack first: the taller, then the wider, then the one that comes first on the page. **/
	public function comesBefore(other:DynamicTextureAtlasPlace):Bool {
		if (height != other.height) return height > other.height;
		if (width != other.width) return width > other.width;
		return y != other.y ? y < other.y : x < other.x;
	}

	public function getRegion():Rectangle return new Rectangle(x, y, width, height);
}

/** The pixels of one packed source: the part of a texture's data they were copied from. **/
class DynamicTextureAtlasSource {
	/** The `TextureData` they are filed under. **/
	public final serial:Int;
	public var place:DynamicTextureAtlasPlace;

	private final region:Rectangle;
	private final revision:Int;

	public function new(texture:Texture) {
		serial = @:privateAccess texture.data.__serial;
		region = texture.region.clone();
		revision = texture.data.contentRevision;
	}

	/** Whether these are the pixels of `texture`, whose data these were filed under. **/
	public function matches(texture:Texture):Bool
		return texture.data.contentRevision == revision && texture.region.equals(region);
}
