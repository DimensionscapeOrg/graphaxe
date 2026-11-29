package cases.textures;

import gx.errors.ArgumentError;
import gx.errors.StateError;
import gx.math.Rectangle;
import gx.textures.Texture;
import gx.textures.TextureData;
import haxe.io.Bytes;
import utest.Assert;
import utest.Test;

@:access(gx.textures.TextureData)
class TexturePixelUpdateTest extends Test
{
	public function testFromPixelsKeepsTheBytesItIsGiven():Void
	{
		var bytes = Bytes.alloc(4 * 4 * 4);
		var texture = Texture.fromPixels(4, 4, bytes, false);
		Assert.isTrue(texture.data.pixels == bytes);
		texture.dispose();
	}

	public function testMarkPixelsChangedRecordsTheRegionForAPartialUpload():Void
	{
		var texture = Texture.fromPixels(8, 8, Bytes.alloc(8 * 8 * 4), false);
		var before = texture.data.contentRevision;
		texture.data.markPixelsChanged(new Rectangle(1, 2, 3, 4));
		Assert.equals(before + 1, texture.data.contentRevision);
		var dirty = texture.data.__dirtyPixelsSince(before);
		Assert.notNull(dirty);
		Assert.equals(1.0, dirty.x);
		Assert.equals(2.0, dirty.y);
		Assert.equals(3.0, dirty.width);
		Assert.equals(4.0, dirty.height);
		texture.dispose();
	}

	public function testMarkPixelsChangedWithoutARegionAsksForTheWholeTexture():Void
	{
		var texture = Texture.fromPixels(8, 8, Bytes.alloc(8 * 8 * 4), false);
		var before = texture.data.contentRevision;
		texture.data.markPixelsChanged(new Rectangle(0, 0, 1, 1));
		texture.data.markPixelsChanged();
		Assert.equals(before + 2, texture.data.contentRevision);
		// No partial region covers the change any more: the renderer uploads everything.
		Assert.isNull(texture.data.__dirtyPixelsSince(before));
		texture.dispose();
	}

	public function testWritePixelsCopiesIntoThePixelsAndRecordsTheRegion():Void
	{
		var bytes = Bytes.alloc(4 * 4 * 4);
		var texture = Texture.fromPixels(4, 4, bytes, false);
		var before = texture.data.contentRevision;
		var patch = Bytes.alloc(2 * 1 * 4);
		for (i in 0...patch.length) patch.set(i, 0x10 + i);
		texture.data.writePixels(1, 2, 2, 1, patch);
		Assert.equals(0x10, bytes.get((2 * 4 + 1) * 4));
		Assert.equals(0x17, bytes.get((2 * 4 + 2) * 4 + 3));
		Assert.equals(0, bytes.get((2 * 4 + 3) * 4));
		var dirty = texture.data.__dirtyPixelsSince(before);
		Assert.notNull(dirty);
		Assert.equals(1.0, dirty.x);
		Assert.equals(2.0, dirty.y);
		texture.dispose();
	}

	public function testRegionsOutsideTheTextureAreRejected():Void
	{
		var texture = Texture.fromPixels(4, 4, Bytes.alloc(4 * 4 * 4), false);
		Assert.raises(function() texture.data.markPixelsChanged(new Rectangle(3, 3, 2, 2)), ArgumentError);
		Assert.raises(function() texture.data.markPixelsChanged(new Rectangle(0, 0, 0, 1)), ArgumentError);
		Assert.raises(function() texture.data.writePixels(0, 0, 2, 2, Bytes.alloc(4)), ArgumentError);
		texture.dispose();
	}

	public function testTexturesWithoutCpuPixelsAreRejected():Void
	{
		var empty = new TextureData(4, 4, null, false);
		Assert.raises(function() empty.markPixelsChanged(), StateError);
		Assert.raises(function() empty.writePixels(0, 0, 1, 1, Bytes.alloc(4)), StateError);

		var texture = Texture.fromPixels(4, 4, Bytes.alloc(4 * 4 * 4), false);
		var data = texture.data;
		texture.dispose();
		Assert.raises(function() data.markPixelsChanged(), StateError);
	}
}
