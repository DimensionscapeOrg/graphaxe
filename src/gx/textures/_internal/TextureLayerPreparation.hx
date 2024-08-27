package gx.textures._internal;

import gx.math.Rectangle;

/** Backend-neutral regional row plan. The publisher keeps this layer unavailable until complete. */
class TextureLayerPreparation {
	public var data(default, null):TextureData;
	public var family(default, null):TextureArrayFamily;
	public var layer(default, null):Int;
	public var revision(default, null):Int;
	public var region(default, null):Rectangle;
	public var rows(default, null):Int = 0;
	public var complete(get, never):Bool;
	private var width:Int;
	private var height:Int;
	private var pma:Bool;
	private var pixels:haxe.io.Bytes;

	public function new(data:TextureData, region:Rectangle) {
		if (data == null || data.disposed || data.arrayFamily == null || data.isRenderTarget()
			|| data.isCompressed() || data.usesMipMapping() || data.width <= 0 || data.height <= 0
			|| data.pixels == null || data.pixels.length != data.width * data.height * 4)
			throw new gx.errors.ArgumentError("Layer preparation requires a live CPU RGBA array member.");
		if (region == null || !Math.isFinite(region.x) || !Math.isFinite(region.y)
			|| !Math.isFinite(region.width) || !Math.isFinite(region.height)
			|| region.x != Std.int(region.x) || region.y != Std.int(region.y)
			|| region.width != Std.int(region.width) || region.height != Std.int(region.height)
			|| region.x < 0 || region.y < 0 || region.width <= 0 || region.height <= 0
			|| region.right > data.width || region.bottom > data.height)
			throw new gx.errors.ArgumentError("Layer preparation requires an integral source region.");
		this.data = data; this.region = region.clone();
		family = data.arrayFamily; layer = data.arrayFamilyLayer; revision = data.contentRevision;
		width = data.width; height = data.height; pma = data.premultipliedAlpha; pixels = data.pixels;
		if (!matches()) throw new gx.errors.ArgumentError("Layer preparation requires compatible frozen membership.");
	}

	public function matches():Bool return !data.disposed && data.arrayFamily == family
		&& data.arrayFamilyLayer == layer && family.getTextureDataAt(layer) == data
		&& data.width == width && data.height == height && data.premultipliedAlpha == pma
		&& family.width == width && family.height == height && family.premultipliedAlpha == pma
		&& !family.isCompressedFamily() && !family.mipMapping && !data.isRenderTarget()
		&& !data.isCompressed() && !data.usesMipMapping() && data.contentRevision == revision
		&& data.pixels == pixels && pixels.length == width * height * 4;

	private function get_complete():Bool return rows == Std.int(region.height);
	public function next(maxBytes:Int):Rectangle {
		if (complete || maxBytes < region.width * 4) return null;
		var count = Math.min(region.height - rows, Math.floor(maxBytes / (region.width * 4)));
		return new Rectangle(region.x, region.y + rows, region.width, count);
	}
	public function acknowledge(part:Rectangle):Void {
		if (part == null || part.x != region.x || part.y != region.y + rows || part.width != region.width
			|| !Math.isFinite(part.height) || part.height != Std.int(part.height) || part.height <= 0 || part.bottom > region.bottom)
			throw new gx.errors.StateError("Invalid layer preparation acknowledgement.");
		rows += Std.int(part.height);
	}
}
