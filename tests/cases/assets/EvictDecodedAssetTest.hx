package cases.assets;

import gx.assets.AssetCatalog;
import gx.assets.AssetCatalogEntry;
import gx.assets.AssetKind;
import gx.assets.AssetManager;
import gx.assets.AssetRef;
import haxe.io.Bytes;
import support.ArtBackend;
import utest.Assert;
import utest.Test;

/** An asset with a decoder goes with what was made of it when it is evicted, and is read again. That was so for JSON only. */
class EvictDecodedAssetTest extends Test
{
	@:keep public static function decode(source:Dynamic):Dynamic return {madeOf: source};

	public function testEachKindIsReadAgain():Void
	{
		for (kind => path in [AssetKind.TEXT => "a.xml", AssetKind.BYTES => "a.bin", AssetKind.XML => "a.xml", AssetKind.JSON => "a.json"])
		{
			var files = new ArtBackend();
			files.texts.set("a.xml", "<a/>");
			files.texts.set("a.json", "{}");
			files.bytes.set("a.bin", Bytes.ofString("bytes"));
			var entry = new AssetCatalogEntry();
			entry.id = entry.residentId = 0;
			entry.kind = entry.decoderSource = kind;
			entry.logicalPath = "a";
			entry.runtimePath = path;
			entry.decoderMethodPath = "cases.assets.EvictDecodedAssetTest.decode";
			var assets = new AssetManager(files);
			assets.setCatalog(new AssetCatalog("test", [entry], [], []));

			var ref = new AssetRef<Dynamic>(0), loaded:Array<Dynamic> = [], fail = (error:Dynamic) -> Assert.fail(Std.string(error));
			assets.load(ref, loaded.push, fail);
			Assert.notNull(loaded[0].madeOf);
			Assert.isTrue(assets.get(ref) == loaded[0]);
			Assert.isTrue(assets.evict(ref));
			Assert.isNull(assets.get(ref), 'still there: $kind');
			assets.load(ref, loaded.push, fail);
			Assert.equals(2, loaded.length);
			Assert.isFalse(loaded[1] == loaded[0], 'not read again: $kind');
			assets.dispose();
		}
	}
}
