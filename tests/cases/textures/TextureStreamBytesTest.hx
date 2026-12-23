package cases.textures;

import gx.assets.AssetManager;
import gx.events.TextureStreamEvent;
import gx.textures.TextureStream;
import gx.textures.TextureStreamOptions;
import support.ArtBackend;
import utest.Assert;
import utest.Test;

/** Textures that take more than 2 GB together, which an `Int` can't count. JavaScript's can, so it is Neko that tells. */
class TextureStreamBytesTest extends Test
{
	static inline final GIGABYTE = 1 << 30;

	public function testMoreThanAnIntHolds():Void
	{
		var files = new ArtBackend();
		files.bytes.set("a.dds", ArtBackend.dds(16, 16));
		var assets = new AssetManager(files), stream = new TextureStream(assets), told = 0.0;
		stream.addEventListener(TextureStreamEvent.CHANGE, event -> told = event.residentBytes);
		for (i in 0...5)
		{
			stream.addPath('$i', "a.dds", 0, 16, 16, null, GIGABYTE);
			stream.request('$i');
			Assert.equals((i + 1) * 1073741824.0, stream.residentBytes);
			Assert.equals(stream.residentBytes, told);
		}
		for (i in 0...5) stream.remove('$i');
		Assert.equals(0.0, stream.residentBytes);
		stream.dispose();
		assets.dispose();
	}

	/** A budget that large is kept to. */
	public function testABudget():Void
	{
		var files = new ArtBackend();
		files.bytes.set("a.dds", ArtBackend.dds(16, 16));
		var assets = new AssetManager(files), stream = new TextureStream(assets, new TextureStreamOptions(0, 3 * 1073741824.0));
		for (i in 0...5)
		{
			stream.addPath('$i', "a.dds", 0, 16, 16, null, GIGABYTE);
			stream.prefetch('$i');
		}
		Assert.equals(3, stream.residentCount);
		stream.dispose();
		assets.dispose();
	}
}
