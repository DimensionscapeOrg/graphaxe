package cases.textures;

import gx.display.BitmapData;
import gx.textures.DynamicTextureAtlas;
import gx.textures.DynamicTextureAtlasOptions;
import gx.textures.Texture;
import gx.textures.TextureOptions;
import haxe.io.Bytes;
import utest.Assert;
import utest.Test;

/** A page whose pixels are premultiplied takes bitmaps and textures that are or aren't, and one that isn't does too. */
class PremultipliedPageTest extends Test {
	static inline final SIZE = 4;

	public function testBitmapsAndTextures():Void {
		for (page in [false, true]) for (given in [false, true]) {
			var options = new DynamicTextureAtlasOptions(32, 32, 1);
			options.premultipliedAlpha = page;
			var atlas = new DynamicTextureAtlas(null, options), said = 'given $given, on a page $page';
			var bitmaps = [for (seed in 1...4) BitmapData.fromBytes(SIZE, SIZE, picture(seed, given), true, given)];
			shows(atlas, atlas.addBitmapData("a", bitmaps[0]), 1, page, '$said, a bitmap');
			atlas.addBitmapData("b", bitmaps[1]);
			atlas.updateBitmapData("a", bitmaps[2]);
			shows(atlas, atlas.getTexture("a"), 3, page, '$said, another in its place');
			shows(atlas, atlas.getTexture("b"), 2, page, '$said, the one beside it');
			var texture = Texture.fromPixels(SIZE, SIZE, picture(4, given), new TextureOptions(1, false, given));
			shows(atlas, atlas.addTexture("c", texture), 4, page, '$said, a texture');
			texture.dispose();
			for (bitmap in bitmaps) bitmap.dispose();
			atlas.dispose();
		}
	}

	/** The picture and the edge of one pixel that is repeated round it are on the page, in the page's own kind of pixels. **/
	static function shows(atlas:DynamicTextureAtlas, texture:Texture, seed:Int, premultiplied:Bool, said:String):Void {
		var region = texture.region, wanted = picture(seed, premultiplied), pixels = atlas.texture.data.pixels, most = 0;
		for (y in -1...SIZE + 1) for (x in -1...SIZE + 1) for (channel in 0...4) {
			var from = ((y < 0 ? 0 : y == SIZE ? SIZE - 1 : y) * SIZE + (x < 0 ? 0 : x == SIZE ? SIZE - 1 : x)) * 4 + channel;
			var at = ((Std.int(region.y) + y) * 32 + Std.int(region.x) + x) * 4 + channel, off = pixels.get(at) - wanted.get(from);
			if (off < 0) off = -off;
			if (off > most) most = off;
		}
		Assert.isTrue(most <= 2, '$said: a color is $most off');
	}

	/** Every color different, a quarter of it each solid, half, a quarter and not there. **/
	static function picture(seed:Int, premultiplied:Bool):Bytes {
		var bytes = Bytes.alloc(SIZE * SIZE * 4);
		for (i in 0...SIZE * SIZE) {
			var alpha = [255, 128, 64, 0][i >> 2];
			for (channel in 0...3) {
				var value = alpha == 0 ? 0 : (i * 13 + channel * 60 + seed * 17) % 256;
				bytes.set(i * 4 + channel, premultiplied ? Math.round(value * alpha / 255) : value);
			}
			bytes.set(i * 4 + 3, alpha);
		}
		return bytes;
	}
}
