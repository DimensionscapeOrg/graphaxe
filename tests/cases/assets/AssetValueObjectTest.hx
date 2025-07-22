package cases.assets;

import gx.assets.AnyAssetRef;
import gx.assets.AssetCacheHint;
import gx.assets.AssetKind;
import gx.assets.AssetLoadPolicy;
import gx.assets.AssetManifest;
import gx.assets.AssetRef;
import gx.assets.BytesRef;
import gx.assets.JsonRef;
import gx.assets.ManifestRef;
import gx.assets.SoundRef;
import gx.assets.TextRef;
import gx.assets.XmlRef;
import gx.audio.ISound;
import haxe.io.Bytes;
import utest.Assert;
import utest.Test;

class AssetValueObjectTest extends Test
{
	public function testAssetAbstractEnumsExposeStablePublicValues():Void
	{
		Assert.equals("auto", AssetCacheHint.AUTO);
		Assert.equals("persist", AssetCacheHint.PERSIST);
		Assert.equals("transient", AssetCacheHint.TRANSIENT);

		Assert.equals("atlas", AssetKind.ATLAS);
		Assert.equals("bitmapFont", AssetKind.BITMAP_FONT);
		Assert.equals("bitmapData", AssetKind.BITMAP_DATA);
		Assert.equals("bytes", AssetKind.BYTES);
		Assert.equals("font", AssetKind.FONT);
		Assert.equals("json", AssetKind.JSON);
		Assert.equals("manifest", AssetKind.MANIFEST);
		Assert.equals("particleEffect", AssetKind.PARTICLE_EFFECT);
		Assert.equals("sound", AssetKind.SOUND);
		Assert.equals("subTexture", AssetKind.SUB_TEXTURE);
		Assert.equals("text", AssetKind.TEXT);
		Assert.equals("texture", AssetKind.TEXTURE);
		Assert.equals("xml", AssetKind.XML);

		Assert.equals("bypassCache", AssetLoadPolicy.BYPASS_CACHE);
		Assert.equals("default", AssetLoadPolicy.DEFAULT);
	}

	public function testSafeTypedAssetRefsPreserveIdsAcrossAliasTypes():Void
	{
		var textRef:TextRef = cast new AssetRef<String>(5);
		var bytesRef:BytesRef = cast new AssetRef<Bytes>(6);
		var xmlRef:XmlRef = cast new AssetRef<Xml>(7);
		var jsonRef:JsonRef<Dynamic> = cast new AssetRef<Dynamic>(8);
		var manifestRef:ManifestRef = cast new AssetRef<AssetManifest>(9);
		var soundRef:SoundRef = cast new AssetRef<ISound>(10);
		var invalidTextRef:TextRef = cast new AssetRef<String>(-1);
		var refs:Array<AnyAssetRef> = [cast textRef, cast bytesRef, cast xmlRef, cast jsonRef, cast manifestRef, cast soundRef];

		Assert.equals(5, textRef.id);
		Assert.equals(6, bytesRef.id);
		Assert.equals(7, xmlRef.id);
		Assert.equals(8, jsonRef.id);
		Assert.equals(9, manifestRef.id);
		Assert.equals(10, soundRef.id);

		Assert.isTrue(textRef.isValid());
		Assert.isTrue(bytesRef.isValid());
		Assert.isTrue(xmlRef.isValid());
		Assert.isTrue(jsonRef.isValid());
		Assert.isTrue(manifestRef.isValid());
		Assert.isTrue(soundRef.isValid());
		Assert.isFalse(invalidTextRef.isValid());

		Assert.same([5, 6, 7, 8, 9, 10], refIds(refs));
	}

	private static function refIds(refs:Array<AnyAssetRef>):Array<Int>
	{
		var result:Array<Int> = [];

		for (ref in refs)
		{
			result.push(ref.id);
		}

		return result;
	}
}
