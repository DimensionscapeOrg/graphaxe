package cases.rendering;

import gx._internal.lime.rendering.GLRenderContext;
import gx.display.Image;
import gx.display.Sprite;
import gx.math.Rectangle;
import gx.rendering.Painter;
import gx.textures.DynamicTextureAtlas;
import gx.textures.DynamicTextureAtlasOptions;
import gx.textures.Texture;
import gx.textures.TextureArrayFamily;
import gx.textures.TextureSmoothing;
import gx.textures._internal.PixelUpdateJournal;
import lime.graphics.opengl.GL;
import support.PictureFixture;
import utest.Assert;
import utest.Test;

/** Of a page that changed here and there, only here and there is sent again. */
@:access(lime.graphics.opengl.GL)
@:access(gx._internal.lime.rendering.GLRenderContext)
@:access(gx.textures.TextureData)
class PageUploadWebGlTest extends Test {
	static inline final SIZE = 256;

	public function testChangesFarApartAreGivenApart():Void {
		var journal = new PixelUpdateJournal();
		journal.reset(10);
		Assert.isNull(journal.regionsSince(9));
		Assert.isNull(journal.regionsSince(10));
		journal.record(11, new Rectangle(0, 0, 20, 20));
		journal.record(12, new Rectangle(1000, 1000, 20, 20));
		journal.record(13, new Rectangle(20, 0, 20, 20));
		Assert.equals(1020.0, journal.since(10).width);
		Assert.same([new Rectangle(0, 0, 40, 20), new Rectangle(1000, 1000, 20, 20)], journal.regionsSince(10));
		Assert.same([new Rectangle(20, 0, 20, 20)], journal.regionsSince(12));
		Assert.isNull(journal.regionsSince(9));
		// Those that cover each other are no reason to send anything twice
		journal.reset(20);
		journal.record(21, new Rectangle(0, 0, 500, 500));
		journal.record(22, new Rectangle(10, 10, 500, 500));
		Assert.equals(1, journal.regionsSince(20).length);
	}

	/** Any number of changes, from any revision: what is given takes them all in, and is never many. */
	public function testEveryChangeIsGiven():Void {
		var seed = 3, below = n -> {
			seed = (seed * 1103515245 + 12345) & 0x7FFFFFFF;
			return (seed >> 8) % n;
		};
		var journal = new PixelUpdateJournal(), made:Array<Rectangle> = [], few = 0;
		journal.reset(0);
		for (revision in 1...700) {
			var rect = new Rectangle(below(960), below(960), 1 + below(64), 1 + below(64));
			made.push(rect);
			journal.record(revision, rect);
			if (revision % 23 != 0) continue;
			for (from in [0, Std.int(revision / 2), revision - 20, revision - 1]) {
				var regions = journal.regionsSince(from), area = 0.0;
				Assert.isTrue(regions.length <= 32);
				for (region in regions) area += region.width * region.height;
				var all = journal.since(from);
				Assert.isTrue(area <= all.width * all.height);
				if (from == revision - 20 && area < all.width * all.height / 4) few++;
				for (i in from...revision) {
					var inside = false;
					for (region in regions) if (region.containsRect(made[i])) inside = true;
					Assert.isTrue(inside, 'change $i of $revision, from $from');
				}
			}
		}
		Assert.isTrue(few > 20, 'Twenty small changes were seldom sent apart: $few');
	}

	#if (js && html5)
	/** The page is the same on the card as in memory, for a page by itself and one in an array. */
	public function testAPageIsKeptUpToDate():Void {
		for (array in [false, true]) {
			var canvas = js.Browser.document.createCanvasElement(), native:Dynamic = canvas.getContext("webgl2");
			if (native == null) {
				Assert.pass();
				continue;
			}
			var previous = GL.context;
			GL.context = cast native;
			var context = new GLRenderContext(), painter = new Painter(), atlas = new DynamicTextureAtlas(null, new DynamicTextureAtlasOptions(SIZE, SIZE, 1));
			var family = array ? new TextureArrayFamily("pages") : null, other = array ? PictureFixture.numbered(SIZE, SIZE).texture() : null;
			if (array) {
				atlas.assignArrayFamily(family, 0);
				family.addTexture(other);
			}
			var page = new Sprite(), image = new Image(atlas.texture);
			image.textureSmoothing = TextureSmoothing.NONE;
			page.addChild(image);

			var pictures:Array<Texture> = [for (i in 0...40) PictureFixture.numbered(8 + i % 9, 8 + i % 7, null, i + 1).texture()];
			for (i in 0...40) atlas.addTexture("p" + i, pictures[i]);
			Assert.equals(expected(atlas), PictureFixture.drawn(painter, context, page, SIZE, SIZE));
			var handle = array ? context.textureArrayHandles.get(family) : context.textureHandles.get(atlas.texture.data);
			Assert.notNull(handle);
			var sent = handle.regionalUploadBytes;

			// Four corners of it, changed between two frames
			for (corner in [new Rectangle(0, 0, 6, 6), new Rectangle(250, 0, 6, 6), new Rectangle(0, 250, 6, 6), new Rectangle(250, 250, 6, 6)])
				atlas.texture.data.__updatePixelRegion(Std.int(corner.x), Std.int(corner.y), 6, 6, PictureFixture.numbered(6, 6, null, 5).pixels);
			Assert.equals(expected(atlas), PictureFixture.drawn(painter, context, page, SIZE, SIZE));
			// The two at the top in one go, as what lies between them is little, and so the two at the foot
			Assert.equals(2 * SIZE * 6 * 4.0, handle.regionalUploadBytes - sent, 'array: $array');

			// Pictures that go, and others that come in their place
			for (i in 0...12) atlas.evict("p" + i * 3);
			for (i in 0...12) atlas.addTexture("q" + i, pictures[i]);
			sent = handle.regionalUploadBytes;
			Assert.equals(expected(atlas), PictureFixture.drawn(painter, context, page, SIZE, SIZE));
			Assert.isTrue(handle.regionalUploadBytes > sent && handle.regionalUploadBytes - sent < SIZE * SIZE * 4);
			sent = handle.regionalUploadBytes;
			PictureFixture.drawn(painter, context, page, SIZE, SIZE);
			Assert.equals(sent, handle.regionalUploadBytes);
			Assert.equals(GL.NO_ERROR, GL.getError());

			page.dispose();
			atlas.dispose();
			for (picture in pictures) picture.dispose();
			if (other != null) other.dispose();
			if (family != null) family.dispose();
			context.dispose();
			GL.context = previous;
		}
	}

	/** Asking the card whether something went wrong waits for it. Only the first array of a size is worth that. */
	public function testOnlyTheFirstArrayOfASizeIsAskedAbout():Void {
		var canvas = js.Browser.document.createCanvasElement(), native:Dynamic = canvas.getContext("webgl2");
		if (native == null) {
			Assert.pass();
			return;
		}
		var previous = GL.context, asked = 0, ask:Dynamic = native.getError;
		GL.context = cast native;
		var context = new GLRenderContext(), painter = new Painter(), families = [], pictures = [];
		native.getError = () -> {
			asked++;
			return Reflect.callMethod(native, ask, []);
		};
		for (size in [32, 32, 32, 48, 48, 32]) {
			var picture = PictureFixture.numbered(size, size, null, pictures.length + 1), texture = picture.texture();
			var family = new TextureArrayFamily("family" + pictures.length, 2), page = new Sprite(), image = new Image(texture);
			family.addTexture(texture);
			image.textureSmoothing = TextureSmoothing.NONE;
			page.addChild(image);
			asked = 0;
			var drawn = PictureFixture.drawn(painter, context, page, size, size);
			Assert.notNull(context.textureArrayHandles.get(family));
			Assert.equals(pictures.length == 0 || pictures.length == 3, asked > 0, 'array ${pictures.length} asked $asked times');
			Assert.equals(drawn, PictureFixture.drawn(painter, context, page, size, size));
			// And what isn't asked about is there all the same
			var alone = new Sprite(), loose = picture.texture(), plain = new Image(loose);
			plain.textureSmoothing = TextureSmoothing.NONE;
			alone.addChild(plain);
			Assert.equals(PictureFixture.drawn(painter, context, alone, size, size), drawn);
			Assert.equals(GL.NO_ERROR, GL.getError());
			alone.dispose();
			loose.dispose();
			page.dispose();
			families.push(family);
			pictures.push(texture);
		}
		for (picture in pictures) picture.dispose();
		for (family in families) family.dispose();
		context.dispose();
		GL.context = previous;
	}

	/** The page as it is in memory, as `PictureFixture.drawn` gives it. */
	static function expected(atlas:DynamicTextureAtlas):String {
		var pixels = atlas.texture.data.pixels;
		return [for (y in 0...SIZE) [for (x in 0...SIZE) {
			var at = (y * SIZE + x) * 4, alpha = pixels.get(at + 3);
			alpha == 0 ? "000000" : StringTools.hex(pixels.get(at) << 16 | pixels.get(at + 1) << 8 | pixels.get(at + 2), 6);
		}].join(" ")].join("\n");
	}
	#end
}
