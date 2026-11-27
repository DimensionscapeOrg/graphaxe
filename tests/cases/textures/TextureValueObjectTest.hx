package cases.textures;

import haxe.io.Bytes;
import gx.assets.PackedTextureVariantFamily;
import gx.display.BitmapData;
import gx.textures.CompressedTextureData;
import gx.textures.CompressedTextureData.CompressedTextureLevel;
import gx.textures.DynamicTextureAtlas;
import gx.textures.DynamicTextureAtlasBuildMode;
import gx.textures.DynamicTextureAtlasOptions;
import gx.textures.Texture;
import gx.textures.TextureData;
import gx.textures.TextureOptions;
import gx.textures.TextureResourceChangeType;
import gx.textures.TextureStreamMode;
import gx.textures.TextureStreamOptions;
import utest.Assert;
import utest.Test;

class TextureValueObjectTest extends Test
{
	public function testTextureOptionsNormalizeCloneAndCopy():Void
	{
		var options = new TextureOptions(-3.0, true, false, true, true, true);
		var clone = options.clone();
		var other = new TextureOptions(2.0, false, true, false, false, false);

		Assert.floatEquals(1.0, options.scale);
		Assert.isTrue(options.mipMapping);
		Assert.isFalse(options.premultipliedAlpha);
		Assert.isTrue(options.forcePotTexture);
		Assert.isTrue(options.repeat);
		Assert.isTrue(options.optimizeForRenderToTexture);

		Assert.isTrue(clone != options);
		Assert.floatEquals(1.0, clone.scale);
		clone.scale = 4.0;
		Assert.floatEquals(1.0, options.scale);

		options.copyFrom(other);
		Assert.floatEquals(2.0, options.scale);
		Assert.isFalse(options.mipMapping);
		Assert.isTrue(options.premultipliedAlpha);
		Assert.isFalse(options.forcePotTexture);
		Assert.isFalse(options.repeat);
		Assert.isFalse(options.optimizeForRenderToTexture);
	}

	public function testTextureStreamOptionsCloneAndDefaultOptionsStayIndependent():Void
	{
		var defaults = new TextureOptions(2.0, true, false, true, true, true);
		var options = new TextureStreamOptions(3, 2048, TextureStreamMode.MANUAL, false, defaults);
		var clone = options.clone();
		var defaultConstructed = new TextureStreamOptions();

		Assert.equals(3, options.maxResidentEntries);
		Assert.equals(2048, options.maxResidentBytes);
		Assert.equals(TextureStreamMode.MANUAL, options.mode);
		Assert.isFalse(options.progressiveLoading);
		Assert.isTrue(options.defaultTextureOptions != defaults);
		Assert.floatEquals(2.0, options.defaultTextureOptions.scale);
		Assert.isTrue(options.defaultTextureOptions.mipMapping);
		Assert.isFalse(options.defaultTextureOptions.premultipliedAlpha);

		defaults.scale = 9.0;
		Assert.floatEquals(2.0, options.defaultTextureOptions.scale);

		Assert.isTrue(clone != options);
		Assert.isTrue(clone.defaultTextureOptions != options.defaultTextureOptions);
		clone.defaultTextureOptions.scale = 5.0;
		Assert.floatEquals(2.0, options.defaultTextureOptions.scale);

		Assert.equals(0, defaultConstructed.maxResidentEntries);
		Assert.equals(0, defaultConstructed.maxResidentBytes);
		Assert.equals(TextureStreamMode.AUTOMATIC, defaultConstructed.mode);
		Assert.isTrue(defaultConstructed.progressiveLoading);
		Assert.isTrue(defaultConstructed.defaultTextureOptions != null);
		Assert.floatEquals(1.0, defaultConstructed.defaultTextureOptions.scale);
	}

	public function testDynamicTextureAtlasOptionsNormalizeCloneAndRejectInvalidValues():Void
	{
		var options = new DynamicTextureAtlasOptions(256, -1, 2, 1.5, cast null);
		var clone = options.clone();

		Assert.equals(256, options.pageWidth);
		Assert.equals(256, options.pageHeight);
		Assert.equals(2, options.padding);
		Assert.floatEquals(1.5, options.scale);
		Assert.equals("CPU", Type.enumConstructor(options.buildMode));

		Assert.isTrue(clone != options);
		clone.pageWidth = 1024;
		clone.pageHeight = 512;
		clone.padding = 9;
		clone.scale = 3.0;
		clone.buildMode = DynamicTextureAtlasBuildMode.GPU;
		Assert.equals(256, options.pageWidth);
		Assert.equals(256, options.pageHeight);
		Assert.equals(2, options.padding);
		Assert.floatEquals(1.5, options.scale);
		Assert.equals("CPU", Type.enumConstructor(options.buildMode));

		assertThrownString(function():Void
		{
			new DynamicTextureAtlasOptions(0);
		}, "DynamicTextureAtlasOptions pageWidth must be positive.");

		assertThrownString(function():Void
		{
			new DynamicTextureAtlasOptions(64, 0);
		}, "DynamicTextureAtlasOptions pageHeight must be positive when specified.");

		assertThrownString(function():Void
		{
			new DynamicTextureAtlasOptions(64, 64, -1);
		}, "DynamicTextureAtlasOptions padding must be zero or greater.");

		assertThrownString(function():Void
		{
			new DynamicTextureAtlasOptions(64, 64, 1, 0.0);
		}, "DynamicTextureAtlasOptions scale must be positive.");

		assertThrownString(function():Void
		{
			new DynamicTextureAtlasOptions(64, 64, 1, Math.NaN);
		}, "DynamicTextureAtlasOptions scale must be positive.");
	}

	public function testCompressedTextureMetadataCalculatesTotalBytesAndPreservesFields():Void
	{
		var levelABytes = Bytes.alloc(10);
		var levelBBytes = Bytes.alloc(4);
		var levelA = new CompressedTextureLevel(64, 32, levelABytes);
		var levelB = new CompressedTextureLevel(32, 16, levelBBytes);
		var data = new CompressedTextureData(PackedTextureVariantFamily.ASTC, 37808, 64, 32, [levelA, null, levelB], "atlas.astc");

		Assert.equals(PackedTextureVariantFamily.RAW, "raw");
		Assert.equals(PackedTextureVariantFamily.ASTC, "astc");
		Assert.equals(PackedTextureVariantFamily.BC7, "bc7");
		Assert.equals(64, levelA.width);
		Assert.equals(32, levelA.height);
		Assert.isTrue(levelA.bytes == levelABytes);

		Assert.equals(PackedTextureVariantFamily.ASTC, data.family);
		Assert.equals(37808, data.internalFormat);
		Assert.equals(64, data.width);
		Assert.equals(32, data.height);
		Assert.equals("atlas.astc", data.sourcePath);
		Assert.equals(3, data.levels.length);
		Assert.equals(14, data.totalBytes);
	}

	public function testDynamicTextureAtlasCpuModeRejectsCompressedTextures():Void
	{
		var compressed = new CompressedTextureData(PackedTextureVariantFamily.ASTC, 37808, 32, 32, [new CompressedTextureLevel(32, 32, Bytes.alloc(16))], "sprite.astc");
		var texture = new Texture(new TextureData(32, 32, null, false, null, new TextureOptions(), compressed));
		var atlas = new DynamicTextureAtlas(null, new DynamicTextureAtlasOptions(64, 64, 0, 1.0, DynamicTextureAtlasBuildMode.CPU));

		assertThrownString(function():Void
		{
			atlas.addTexture("compressed", texture);
		}, "DynamicTextureAtlas CPU mode cannot pack compressed textures. Use GPU mode or promote them to whole pages in a book instead.");

		atlas.dispose();
		texture.dispose();
	}

	public function testDynamicTextureAtlasCpuPageUploadsOnlyWhatIsAdded():Void
	{
		var atlas = new DynamicTextureAtlas(null, new DynamicTextureAtlasOptions(64, 64, 2, 1.0, DynamicTextureAtlasBuildMode.CPU));
		var bitmap = new BitmapData(8, 6, true, 0xFF336699);
		atlas.addBitmapData("first", bitmap);
		var data = atlas.texture.data;

		for (name in ["bitmap", "texture"])
		{
			var before = data.contentRevision;
			if (name == "bitmap") atlas.addBitmapData(name, bitmap);
			else
			{
				var texture = Texture.fromBitmapData(bitmap);
				atlas.addTexture(name, texture);
				texture.dispose();
			}

			var region = atlas.getRegion(name), dirty = @:privateAccess data.__dirtyPixelsSince(before);
			Assert.notNull(dirty, "Adding to a page should upload the part of it that changed, and not the whole of it.");
			if (dirty == null) continue;
			Assert.equals(region.x - 2, dirty.x);
			Assert.equals(region.y - 2, dirty.y);
			Assert.equals(12.0, dirty.width);
			Assert.equals(10.0, dirty.height);
			// Its edge is extruded as far as the padding.
			for (at in [{x: 0, y: 0}, {x: -2, y: -2}, {x: 9, y: 7}])
			{
				var offset = ((Std.int(region.y) + at.y) * 64 + Std.int(region.x) + at.x) * 4;
				Assert.equals(0x33, data.pixels.get(offset));
				Assert.equals(0x66, data.pixels.get(offset + 1));
				Assert.equals(0x99, data.pixels.get(offset + 2));
				Assert.equals(0xFF, data.pixels.get(offset + 3));
			}
		}

		Assert.equals(0x33, data.pixels.get((Std.int(atlas.getRegion("first").y) * 64 + Std.int(atlas.getRegion("first").x)) * 4));
		atlas.dispose();
		bitmap.dispose();
	}

	public function testTextureEnumsExposeStableConstructors():Void
	{
		Assert.equals("PAGE_ADDED", Type.enumConstructor(TextureResourceChangeType.PAGE_ADDED));
		Assert.equals("LOAD_FAILED", Type.enumConstructor(TextureResourceChangeType.LOAD_FAILED));
		Assert.equals("CLEARED", Type.enumConstructor(TextureResourceChangeType.CLEARED));
		Assert.equals("MANUAL", Type.enumConstructor(TextureStreamMode.MANUAL));
		Assert.equals("AUTOMATIC", Type.enumConstructor(TextureStreamMode.AUTOMATIC));
		Assert.equals("AUTO", Type.enumConstructor(DynamicTextureAtlasBuildMode.AUTO));
		Assert.equals("CPU", Type.enumConstructor(DynamicTextureAtlasBuildMode.CPU));
		Assert.equals("GPU", Type.enumConstructor(DynamicTextureAtlasBuildMode.GPU));
	}

	private static function assertThrownString(callback:Void->Void, expectedMessage:String):Void
	{
		var thrown:Dynamic = null;

		try
		{
			callback();
		}
		catch (error:Dynamic)
		{
			thrown = error;
		}

		Assert.notNull(thrown);
		Assert.equals(expectedMessage, Std.string(thrown));
	}
}
