package cases.build;

import gx.build.ProjectSpec.AssetRule;
import gx.tools.build.internal.PathTools;
import gx.tools.build.internal.ResolvedProject;
import gx.tools.build.internal.TexturePipelineBuilder;
import gx.assets._internal.FileAssetSource;
import gx.textures.Ktx2Reader;
import support.Ktx2Fixture;
import sys.io.File;
import utest.Assert;
import utest.Test;

/** Set GRAPHAXE_KTX to Khronos' native ktx executable to run encoder interoperability checks. */
class TextureCookingTest extends Test
{
	public function testNativeSourceReadsInPlaceAndCloses():Void
	{
		var root = PathTools.join(Sys.getCwd(), ".tmp/tests/ktx-source-" + Std.string(Date.now().getTime()));
		PathTools.ensureDirectory(root);
		var path = PathTools.join(root, "source.ktx2"); File.saveBytes(path, Ktx2Fixture.rgba());
		var source = new FileAssetSource(path); var reader = new Ktx2Reader(source);
		var destination = haxe.io.Bytes.alloc(40);
		reader.readRows(0, 2, 1, destination, 4);
		Assert.equals(0, destination.get(0)); Assert.equals(65, destination.get(5));
		Assert.equals(0, destination.get(39));
		Assert.raises(function() source.readAt(-1, destination, 0, 1));
		Assert.raises(function() source.readAt(source.length, destination, 0, 1));
		source.close(); source.close();
		Assert.raises(function() reader.readRows(0, 0, 1, destination));
		// A closed source must not retain an open descriptor (notably on Windows).
		sys.FileSystem.rename(path, PathTools.join(root, "closed.ktx2"));
		Assert.isTrue(sys.FileSystem.exists(PathTools.join(root, "closed.ktx2")));
	}

	public function testKhronosCookCacheAndMipReads():Void
	{
		if (Sys.getEnv("GRAPHAXE_KTX") == null)
		{
			Sys.println("Skipping Khronos encoder interoperability: set GRAPHAXE_KTX to run it.");
			Assert.pass("Encoder interoperability requires GRAPHAXE_KTX."); return;
		}
		var root = PathTools.join(Sys.getCwd(), ".tmp/tests/ktx-cook-" + Std.string(Date.now().getTime()));
		PathTools.ensureDirectory(PathTools.join(root, "assets"));
		File.saveBytes(PathTools.join(root, "assets/ship.png"), Ktx2Fixture.png());
		var asset = AssetRule.texture("assets"); asset.texturePack.cook = true;
		var project = new ResolvedProject(); project.cwd = root; project.assets.push(asset);
		var first = TexturePipelineBuilder.prepare(project, "windows", false, true);
		Assert.equals(1, first[0].generatedVariants.length);
		var cooked = PathTools.join(first[0].rootDirectory, first[0].generatedVariants[0].relativePath);
		var source = new FileAssetSource(cooked); var reader = new Ktx2Reader(source);
		Assert.isTrue(source.streaming); Assert.equals(1, reader.levelCount);
		var pixels = reader.readLevel(0); Assert.equals(128, pixels.length);
		for (y in 0...4) for (x in 0...8)
		{
			var p = (y * 8 + x) * 4;
			Assert.equals(x * 31, pixels.get(p)); Assert.equals(y * 63, pixels.get(p + 1));
			Assert.equals(71, pixels.get(p + 2)); Assert.equals((x + y) * 23, pixels.get(p + 3));
		}
		source.close(); source.close(); Assert.raises(function() reader.readLevel(0));
		var second = TexturePipelineBuilder.prepare(project, "windows", false, true);
		Assert.equals(0, second[0].generatedVariants.length); Assert.equals(1, second[0].reusedVariantCount);
		asset.texturePack.mipmaps = true;
		var third = TexturePipelineBuilder.prepare(project, "windows", false, true);
		Assert.equals(1, third[0].generatedVariants.length);
		source = new FileAssetSource(cooked); reader = new Ktx2Reader(source);
		Assert.equals(4, reader.levelCount); Assert.equals(4, reader.readLevel(3).length); source.close();
		// Metadata validation uses the same maintained tool, not our own reader alone.
		Assert.equals(0, Sys.command(Sys.getEnv("GRAPHAXE_KTX"), ["validate", cooked]));
		var astcPath = PathTools.join(root, "astc.ktx2");
		Assert.equals(0, Sys.command(Sys.getEnv("GRAPHAXE_KTX"), ["create", "--format", "ASTC_6x6_UNORM_BLOCK",
			"--assign-tf", "linear", "--assign-primaries", "none", "--generate-mipmap", PathTools.join(root, "assets/ship.png"), astcPath]));
		source = new FileAssetSource(astcPath); reader = new Ktx2Reader(source);
		Assert.equals(gx.assets.PackedTextureVariantFamily.ASTC, reader.family);
		Assert.equals(6, reader.blockWidth); Assert.equals(6, reader.blockHeight);
		Assert.equals(4, reader.levelCount); Assert.equals(32, reader.readLevel(0).length);
		source.close();
	}
}
