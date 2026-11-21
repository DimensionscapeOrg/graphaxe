package cases.assets;

import gx._internal.lime.assets.LimeAssetBackend;
import gx.assets.AssetCatalog;
import gx.assets.AssetCatalogEntry;
import gx.assets.AssetKind;
import gx.assets.AssetManager;
import gx.assets.AssetRef;
import gx.assets.BytesAssetSource;
import gx.assets.IAssetByteSource;
import gx.assets._internal.AssetPackIndex;
import gx.textures.Ktx2Reader;
import gx.textures.Texture;
import haxe.io.Bytes;
import support.Ktx2Fixture;
import utest.Assert;
import utest.Test;

class AssetPackLoadingTest extends Test
{
	public function testTypedAssetsAndOwnedSlicesShareOnePack():Void
	{
		var packPath = "_graphaxe/packs/startup.gxpack";
		var imagePath = "art/ship.ktx2";
		var textPath = "boot/message.txt";
		var backend = new PackTestBackend(packPath, fixture(imagePath, textPath));
		var assets = new AssetManager(backend);
		var catalog = new AssetCatalog("test", [entry(0, textPath, AssetKind.TEXT), entry(1, imagePath, AssetKind.TEXTURE)], [], [],
			[imagePath => packPath, textPath => packPath]);
		assets.setCatalog(catalog);

		var value:String = null;
		assets.load(new AssetRef<String>(0), function(result) value = result, fail);
		Assert.equals("hello from the archive", value);
		assets.setCatalog(catalog);
		assets.loadText("loose", "loose.txt", function(result) value = result, fail);
		Assert.equals("loose text", value);
		var loaded:Texture = null;
		assets.load(new AssetRef<Texture>(1), function(result) loaded = result, fail);
		Assert.notNull(loaded);
		Assert.equals(8, loaded.nativeWidth);
		Assert.equals(4, loaded.nativeHeight);
		Assert.equals(1, backend.opens);

		var slice:IAssetByteSource = null;
		assets.openByteSource("./" + imagePath, function(source) slice = source, fail);
		assets.dispose();
		Assert.isTrue(slice.streaming);
		Assert.equals(0, backend.source.closes);
		var row = Bytes.alloc(32);
		new Ktx2Reader(slice).readRows(0, 2, 1, row);
		Assert.equals(65, row.get(1));
		slice.close();
		slice.close();
		Assert.equals(1, backend.source.closes);
		Assert.raises(function() slice.readAt(0, row, 0, 1));
	}

	private static function fixture(imagePath:String, textPath:String):Bytes
	{
		var image = Ktx2Fixture.rgba();
		var text = Bytes.ofString("hello from the archive");
		var imageOffset = 48;
		var textOffset = (imageOffset + image.length + 15) & ~15;
		var data = Bytes.alloc(textOffset + text.length);
		data.blit(0, Bytes.ofString(AssetPackIndex.MAGIC), 0, 8);
		data.setInt32(8, 2);
		data.setInt32(12, data.length);
		data.blit(16, Bytes.ofHex(AssetPackIndex.key(imagePath)), 0, 8);
		data.setInt32(24, imageOffset);
		data.setInt32(28, image.length);
		data.blit(32, Bytes.ofHex(AssetPackIndex.key(textPath)), 0, 8);
		data.setInt32(40, textOffset);
		data.setInt32(44, text.length);
		data.blit(imageOffset, image, 0, image.length);
		data.blit(textOffset, text, 0, text.length);
		return data;
	}

	private static function entry(id:Int, path:String, kind:AssetKind):AssetCatalogEntry
	{
		var entry = new AssetCatalogEntry();
		entry.id = id;
		entry.kind = kind;
		entry.logicalPath = path;
		entry.runtimePath = path;
		return entry;
	}

	private static function fail(error:Dynamic):Void throw error;
}

private class PackTestBackend extends LimeAssetBackend
{
	private final path:String;
	public final source:PackTestSource;
	public var opens = 0;

	public function new(path:String, bytes:Bytes)
	{
		super();
		this.path = path;
		source = new PackTestSource(bytes);
	}

	override public function openByteSource(asset:String, onComplete:IAssetByteSource->Void, onError:Dynamic->Void):Void
	{
		opens++;
		if (asset == path) onComplete(source);
		else onError("Unexpected byte source: " + asset);
	}

	override public function loadText(path:String, onComplete:String->Void, onError:Dynamic->Void):Void
	{
		if (path == "loose.txt") onComplete("loose text");
		else onError("Unexpected loose load: " + path);
	}
}

private class PackTestSource extends BytesAssetSource
{
	public var closes = 0;

	public function new(bytes:Bytes) super(bytes);

	override private function get_streaming():Bool return true;

	override public function close():Void
	{
		closes++;
		super.close();
	}
}
