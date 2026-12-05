package support;

import gx.math.Rectangle;
import gx.textures.Texture;
import gx.textures.TextureData;
import gx.textures.TextureTree;
import haxe.ds.ObjectMap;

/**
 * What must be true of packed pictures however they are packed: each is whole, with its edge repeated round it, on a page
 * it doesn't leave, and nobody else is on its pixels. Says nothing of where on a page a picture is.
 */
class PageAudit {
	/** The pixels `texture` is of, as they are stored (no frame, turn or mirroring), with `border` more on each side. **/
	public static function stored(texture:Texture, border:Int = 0):PictureFixture {
		var at = pixelRegion(texture), data = texture.data;
		var picture = new PictureFixture(Std.int(at.width) + border * 2, Std.int(at.height) + border * 2);
		if (data.pixels != null) {
			for (y in 0...picture.height) for (x in 0...picture.width) {
				var px = Std.int(at.x) - border + x, py = Std.int(at.y) - border + y;
				if (px >= 0 && py >= 0 && px < data.width && py < data.height)
					picture.set(x, y, data.pixels.getInt32((py * data.width + px) * 4));
			}
			return picture;
		}
		// A page that keeps no copy in memory is read back from the card
		var whole = new Texture(data, null, null, false), bitmap = whole.toBitmapData();
		for (y in 0...picture.height) for (x in 0...picture.width) {
			picture.set(x, y, swapped(bitmap.getPixel32(Std.int(at.x) - border + x, Std.int(at.y) - border + y)));
		}
		bitmap.dispose();
		return picture;
	}

	/** `picture` with its outermost pixels repeated `border` times on each side, as pages have it so that smooth edges don't take in a neighbor. **/
	public static function extruded(picture:PictureFixture, border:Int):PictureFixture {
		var out = new PictureFixture(picture.width + border * 2, picture.height + border * 2);
		for (y in 0...out.height) for (x in 0...out.width)
			out.set(x, y, picture.get(within(x - border, picture.width), within(y - border, picture.height)));
		return out;
	}

	/** `picture`, whose pixels are as they are stored, as it is seen (`GlRig.draw`), or the other way about. **/
	public static function argb(picture:PictureFixture):PictureFixture {
		var out = new PictureFixture(picture.width, picture.height);
		for (y in 0...out.height) for (x in 0...out.width) out.set(x, y, swapped(picture.get(x, y)));
		return out;
	}

	/** The first pixel in which `is` differs from `should` by more than `slack` in any part of its color, or null. **/
	public static function unlike(is:PictureFixture, should:PictureFixture, slack:Int = 0):Null<String> {
		if (is.width != should.width || is.height != should.height) return 'it is ${is.width} by ${is.height}, not ${should.width} by ${should.height}';
		for (y in 0...is.height) for (x in 0...is.width) {
			var a = is.get(x, y), b = should.get(x, y);
			if (a != b) for (shift in [0, 8, 16, 24]) if (Math.abs(((a >>> shift) & 255) - ((b >>> shift) & 255)) > slack)
				return 'pixel $x, $y is ${StringTools.hex(a, 8)}, not ${StringTools.hex(b, 8)}';
		}
		return null;
	}

	static inline function swapped(color:Int):Int return (color & 0xFF00FF00) | ((color >>> 16) & 255) | ((color & 255) << 16);

	/** Null if `texture` is `picture` with `border` pixels of edge round it, or what is wrong. **/
	public static function wrong(texture:Texture, picture:PictureFixture, border:Int):Null<String> {
		if (texture == null) return "no texture";
		if (texture.data == null || texture.data.disposed) return "its page is gone";
		var at = pixelRegion(texture);
		if (at.width != picture.width || at.height != picture.height) return 'it is ${at.width} by ${at.height}, not ${picture.width} by ${picture.height}';
		if (at.x < border || at.y < border || at.right > texture.data.width - border || at.bottom > texture.data.height - border) return 'it leaves its page: $at';
		var is = stored(texture, border), should = extruded(picture, border);
		for (y in 0...is.height) for (x in 0...is.width) if (is.get(x, y) != should.get(x, y))
			return 'pixel ${x - border}, ${y - border} is ${StringTools.hex(is.get(x, y), 8)}, not ${StringTools.hex(should.get(x, y), 8)}';
		return null;
	}

	/**
	 * Null if `tree` holds just the pictures of `expected`, each whole and none on another, on no more pages than have
	 * something on them, or what is wrong. Names given the same `PictureFixture` may share its pixels.
	 */
	public static function check(tree:TextureTree, expected:Map<String, PictureFixture>, border:Int):Null<String> {
		var names = [for (name in expected.keys()) name], pages = new ObjectMap<TextureData, Array<{name:String, at:Rectangle}>>(), used = 0;
		if (tree.textureCount != names.length) return 'it has ${tree.textureCount} pictures, not ${names.length}';
		for (name in names) {
			if (!tree.hasTexture(name)) return 'it has lost $name';
			var texture = tree.getTexture(name), fault = wrong(texture, expected.get(name), border);
			if (fault != null) return '$name: $fault';
			var entry = tree.getEntry(name);
			if (!entry.available || entry.texture != texture || entry.id != name) return '$name: its entry is of something else';
			if (entry.page == null || !entry.page.active || tree.getPage(entry.pageId) != entry.page) return '$name: its page is not one of the tree\'s';
			var others = pages.get(texture.data), at = pixelRegion(texture);
			at = new Rectangle(at.x - border, at.y - border, at.width + border * 2, at.height + border * 2);
			if (others == null) {
				pages.set(texture.data, others = []);
				used++;
			}
			for (other in others) {
				var sameRoom = other.at.x == at.x && other.at.y == at.y && other.at.width == at.width && other.at.height == at.height;
				if (sameRoom && expected.get(other.name) == expected.get(name)) continue;
				if (at.x < other.at.right && other.at.x < at.right && at.y < other.at.bottom && other.at.y < at.bottom) return '$name is on ${other.name}';
			}
			others.push({name: name, at: at});
		}
		if (tree.pageCount != used) return 'it has ${tree.pageCount} pages, and $used have something on them';
		var entries = 0;
		for (id in tree.getPageIds()) entries += tree.getPage(id).entryCount;
		if (entries != names.length) return 'its pages say they have $entries pictures, not ${names.length}';
		return null;
	}

	/** Where `texture` is on its page, in pixels. **/
	public static function pixelRegion(texture:Texture):Rectangle {
		var at = texture.region, scale = texture.scale;
		return new Rectangle(Math.round(at.x * scale), Math.round(at.y * scale), Math.round(at.width * scale), Math.round(at.height * scale));
	}

	static function within(value:Int, size:Int):Int return value < 0 ? 0 : value >= size ? size - 1 : value;
}
