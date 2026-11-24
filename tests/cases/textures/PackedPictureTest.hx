package cases.textures;

import gx.errors.ArgumentError;
import gx.math.Rectangle;
import gx.textures.DynamicTextureAtlas;
import gx.textures.DynamicTextureAtlasOptions;
import gx.textures.Texture;
import gx.textures.TextureAtlas;
import gx.textures.TextureTree;
import gx.textures.TextureTreeOptions;
import support.PictureFixture;
import utest.Assert;
import utest.Test;

/** Cropped and mirrored pictures, and sheets of them, in atlases and the texture tree. */
class PackedPictureTest extends Test {
	public function testAMirroredTextureSwapsItsCoordinates():Void {
		var sheet = PictureFixture.numbered(16, 16).texture();
		var region = new Rectangle(4, 2, 8, 4), plain = Texture.fromTexture(sheet, region);
		var x = Texture.fromTexture(sheet, region, null, false, true), y = Texture.fromTexture(sheet, region, null, false, false, true);
		same([4 / 16, 2 / 16, 12 / 16, 6 / 16], plain);
		same([12 / 16, 2 / 16, 4 / 16, 6 / 16], x);
		same([4 / 16, 6 / 16, 12 / 16, 2 / 16], y);
		Assert.isTrue(x.flipX && !x.flipY && y.flipY && !y.flipX && !plain.flipX && !plain.flipY);
		Assert.equals(8.0, x.width);
		// A rotated region lies on its side: across the picture is down the page
		var turned = Texture.fromTexture(sheet, region, null, true, true);
		same([4 / 16, 6 / 16, 12 / 16, 2 / 16], turned);
		sheet.dispose();
	}

	public function testAViewIntoAMirroredTextureIsThatPartOfWhatItShows():Void {
		var sheet = PictureFixture.numbered(16, 16).texture(), mirrored = Texture.fromTexture(sheet, new Rectangle(4, 0, 8, 16), null, false, true);
		// The left quarter of the mirrored picture is the right quarter of the stored one, mirrored
		var left = mirrored.subTexture(new Rectangle(0, 0, 2, 16));
		Assert.isTrue(left.flipX);
		Assert.equals(10.0, left.region.x);
		// Mirroring it again is the picture as it is stored
		Assert.isFalse(Texture.fromTexture(mirrored, null, null, false, true).flipX);
		sheet.dispose();
	}

	public function testAnAtlasReadsMirroredFrames():Void {
		var sheet = PictureFixture.numbered(16, 16).texture();
		var atlas = TextureAtlas.fromXml(sheet, '<TextureAtlas imagePath="s.png"><SubTexture name="w" x="1" y="2" width="4" height="5"/>'
			+ '<SubTexture name="e" x="1" y="2" width="4" height="5" frameX="-3" frameY="0" frameWidth="9" frameHeight="5" flipX="true"/>'
			+ '<SubTexture name="u" x="1" y="2" width="4" height="5" flipY="true"/></TextureAtlas>');
		Assert.isFalse(atlas.getTexture("w").flipX);
		Assert.isTrue(atlas.getTexture("e").flipX && !atlas.getTexture("e").flipY && atlas.getFlipX("e"));
		Assert.isTrue(atlas.getTexture("u").flipY && atlas.getFlipY("u"));
		Assert.equals(9.0, atlas.getTexture("e").width);
		atlas.removeRegion("e");
		Assert.isFalse(atlas.getFlipX("e"));
		atlas.dispose();
	}

	public function testABitmapOfAMirroredTextureIsMirrored():Void {
		var picture = PictureFixture.numbered(6, 4), texture = picture.texture();
		var bitmap = Texture.fromTexture(texture, null, null, false, true, false).toBitmapData();
		var expected = picture.mirrored(true, false).texture().toBitmapData();
		for (y in 0...4) for (x in 0...6) Assert.equals(expected.getPixel32(x, y), bitmap.getPixel32(x, y));
		// Cropped, the mirrored part lands where the frame says
		var crop = Texture.fromTexture(texture, new Rectangle(1, 1, 3, 2), new Rectangle(-2, 0, 6, 3), false, true, true).toBitmapData(true);
		Assert.equals(6, crop.width);
		var flipped = picture.cut(1, 1, 3, 2).mirrored(true, true).texture().toBitmapData();
		for (y in 0...2) for (x in 0...3) Assert.equals(flipped.getPixel32(x, y), crop.getPixel32(x + 2, y));
		Assert.equals(0, crop.getPixel32(0, 0));
		texture.dispose();
	}

	public function testATreePacksACroppedPictureAtTheSizeItIsCroppedTo():Void {
		var tree = tree(64), sheet = PictureFixture.numbered(48, 48).texture();
		var picture = Texture.fromTexture(sheet, new Rectangle(5, 7, 6, 4), new Rectangle(-10, -3, 32, 32), false, true);
		var packed = tree.addTexture("a", picture);
		Assert.equals(6.0, packed.region.width);
		Assert.equals(4.0, packed.region.height);
		Assert.equals(32.0, packed.width);
		Assert.equals(-10.0, packed.frameX);
		Assert.isTrue(packed.flipX);
		// A sheet bigger than half a page doesn't stop its frames from sharing one
		tree.addTexture("b", Texture.fromTexture(sheet, new Rectangle(20, 20, 8, 8)));
		Assert.equals(1, tree.pageCount);
		assertPacked(tree, "a", PictureFixture.numbered(48, 48).cut(5, 7, 6, 4));
		assertPacked(tree, "b", PictureFixture.numbered(48, 48).cut(20, 20, 8, 8));
		tree.dispose();
		sheet.dispose();
	}

	public function testATreePacksAPictureWithSeveralNamesOnce():Void {
		var tree = tree(32), picture = PictureFixture.numbered(20, 20), texture = picture.texture();
		var west = tree.addTexture("west", texture);
		var east = tree.addTexture("east", Texture.fromTexture(texture, null, null, false, true));
		Assert.equals(1, tree.pageCount);
		Assert.equals(west.region.x, east.region.x);
		Assert.isTrue(east.flipX && !west.flipX);
		// Its space is kept until the last name goes
		Assert.isTrue(tree.evict("west"));
		assertPacked(tree, "east", picture);
		tree.addTexture("other", PictureFixture.numbered(20, 20, null, 2).texture());
		Assert.equals(2, tree.pageCount);
		assertPacked(tree, "east", picture);
		Assert.isTrue(tree.evict("east"));
		Assert.equals(1, tree.pageCount);
		// Pixels that have changed since aren't the same picture
		tree.dispose();
		texture.dispose();
	}

	public function testCompactingKeepsSharedPicturesSharedAndInPlace():Void {
		var atlas = new DynamicTextureAtlas(null, new DynamicTextureAtlasOptions(64, 64, 1));
		var gone = PictureFixture.numbered(16, 16, null, 2).texture(), picture = PictureFixture.numbered(12, 10), texture = picture.texture();
		atlas.addTexture("gone", gone);
		atlas.addTexture("w", Texture.fromTexture(texture, null, new Rectangle(-1, -2, 20, 20)));
		atlas.addTexture("e", Texture.fromTexture(texture, null, new Rectangle(-7, -2, 20, 20), false, true));
		atlas.evict("gone");
		Assert.isTrue(atlas.compact());
		var w = atlas.getTexture("w"), e = atlas.getTexture("e");
		Assert.equals(w.region.x, e.region.x);
		Assert.equals(w.region.y, e.region.y);
		Assert.equals(1.0, w.region.x);
		Assert.isTrue(e.flipX && e.frameX == -7 && w.frameX == -1 && !w.flipX);
		assertPixels(w, picture);
		// And a third name still finds them
		Assert.equals(w.region.x, atlas.addTexture("w2", texture).region.x);
		atlas.evict("w");
		atlas.evict("e");
		assertPixels(atlas.getTexture("w2"), picture);
		atlas.evict("w2");
		Assert.equals(1.0, atlas.addTexture("again", gone).region.x);
		atlas.dispose();
		gone.dispose();
		texture.dispose();
	}

	public function testASharedPictureCantBeChangedUnderOneOfItsNames():Void {
		var atlas = new DynamicTextureAtlas(null, new DynamicTextureAtlasOptions(64, 64, 1));
		var texture = PictureFixture.numbered(8, 8).texture(), bitmap = PictureFixture.numbered(8, 8, null, 5).texture().toBitmapData();
		atlas.addTexture("a", texture);
		atlas.addTexture("b", texture);
		Assert.raises(() -> atlas.updateBitmapData("a", bitmap), ArgumentError);
		atlas.evict("b");
		atlas.updateBitmapData("a", bitmap);
		// "a" is no longer a copy of the texture, so the next name for that takes space of its own
		Assert.isTrue(atlas.addTexture("c", texture).region.x != atlas.getTexture("a").region.x);
		atlas.dispose();
		texture.dispose();
	}

	public function testAddingAPictureSendsOnlyItsPartOfThePage():Void {
		var atlas = new DynamicTextureAtlas(null, new DynamicTextureAtlasOptions(256, 256, 2));
		atlas.addTexture("a", PictureFixture.numbered(10, 10).texture());
		var before = atlas.texture.data.contentRevision;
		atlas.addTexture("b", PictureFixture.numbered(10, 10, null, 2).texture());
		var sent = @:privateAccess atlas.texture.data.__dirtyPixelsSince(before);
		Assert.notNull(sent);
		Assert.equals(14.0, sent.width);
		Assert.equals(14.0, sent.height);
		before = atlas.texture.data.contentRevision;
		atlas.addBitmapData("c", PictureFixture.numbered(6, 6, null, 3).texture().toBitmapData());
		sent = @:privateAccess atlas.texture.data.__dirtyPixelsSince(before);
		Assert.notNull(sent);
		Assert.equals(10.0, sent.width);
		assertPixels(atlas.getTexture("b"), PictureFixture.numbered(10, 10, null, 2));
		assertPixels(atlas.getTexture("c"), PictureFixture.numbered(6, 6, null, 3));
		atlas.dispose();
	}

	static function tree(page:Int):TextureTree return new TextureTree(null, new TextureTreeOptions(page, page, 1));

	static function assertPacked(tree:TextureTree, id:String, picture:PictureFixture, ?pos:haxe.PosInfos):Void
		assertPixels(tree.getTexture(id), picture, pos);

	/** The page has `picture` where `texture` is on it, with its edges repeated around it. **/
	static function assertPixels(texture:Texture, picture:PictureFixture, ?pos:haxe.PosInfos):Void {
		var data = texture.data, left = Std.int(texture.region.x), top = Std.int(texture.region.y), wrong = 0;
		for (y in -1...picture.height + 1) for (x in -1...picture.width + 1) {
			var px = x < 0 ? 0 : x >= picture.width ? picture.width - 1 : x, py = y < 0 ? 0 : y >= picture.height ? picture.height - 1 : y;
			if (data.pixels.getInt32(((top + y) * data.width + left + x) * 4) != picture.get(px, py)) wrong++;
		}
		Assert.equals(0, wrong, 'wrong pixels: $wrong', pos);
	}

	static function same(expected:Array<Float>, texture:Texture, ?pos:haxe.PosInfos):Void
		Assert.same(expected, [texture.u1, texture.v1, texture.u2, texture.v2], true, null, 1e-6, pos);
}
